{% macro iceberg_timestamp(column_name) %}
    cast({{ column_name }} as timestamp_ntz(6))
{% endmacro %}

{% macro clean_text(column_name, case_style='none') %}
    {% if case_style == 'lower' %}
        lower(trim({{ column_name }}))
    {% elif case_style == 'upper' %}
        upper(trim({{ column_name }}))
    {% elif case_style == 'initcap' %}
        initcap(trim({{ column_name }}))
    {% else %}
        trim({{ column_name }})
    {% endif %}
{% endmacro %}

{% macro valid_between(column_name, minimum, maximum, allow_null=false) %}
    (
        {% if allow_null %}
            {{ column_name }} is null or
        {% endif %}
        {{ column_name }} between {{ minimum }} and {{ maximum }}
    )
{% endmacro %}

{% macro safe_divide(numerator, denominator, decimal_places=2) %}
    round(
        {{ numerator }} / nullif({{ denominator }}, 0),
        {{ decimal_places }}
    )
{% endmacro %}

{% macro source_booking_is_well_formed(alias='b') %}
    {#
      Blocking source contract. A one-night stay is structurally valid source
      data even though the serving scope below deliberately excludes it.
    #}
    (
        {{ alias }}.booking_id is not null
        and {{ alias }}.listing_id is not null
        and {{ alias }}.booking_date is not null
        and {{ alias }}.created_at is not null
        and {{ alias }}.nights_booked is not null
        and {{ alias }}.nights_booked > 0
        and {{ alias }}.booking_amount is not null
        and {{ alias }}.booking_amount >= 0
        and coalesce({{ alias }}.cleaning_fee, 0) >= 0
        and coalesce({{ alias }}.service_fee, 0) >= 0
        and {{ alias }}.booking_status is not null
        and lower(trim({{ alias }}.booking_status)) in ('confirmed', 'cancelled')
    )
{% endmacro %}

{% macro canonical_booking_is_valid(alias='b') %}
    {# Canonical serving eligibility: well-formed and longer than one night. #}
    (
        {{ source_booking_is_well_formed(alias) }}
        and {{ alias }}.nights_booked > 1
    )
{% endmacro %}

{% macro incremental_watermark(source_expression, target_column='created_at', lookback_days=none, source_tie_breaker=none, target_tie_breaker=none) %}
    {#
      Incremental sources are expected to be mutable/upsert feeds. Re-read a
      bounded lookback window so late-arriving rows and rows sharing the
      watermark timestamp are merged again. A zero-day lookback is supported
      only when a source and target tie-breaker are supplied.
    #}
    {% set configured_lookback_days = var('incremental_lookback_days', 3) %}
    {% set effective_lookback_days = configured_lookback_days if lookback_days is none else lookback_days %}

    {% if effective_lookback_days < 0 %}
        {{ exceptions.raise_compiler_error('incremental lookback_days must be zero or greater') }}
    {% endif %}

    {% if effective_lookback_days == 0 and (source_tie_breaker is none or target_tie_breaker is none) %}
        {{ exceptions.raise_compiler_error(
            'A zero-day incremental lookback requires both source_tie_breaker and target_tie_breaker'
        ) }}
    {% elif effective_lookback_days > 0 %}
        {{ source_expression }} >= (
            select dateadd(
                day,
                -{{ effective_lookback_days }},
                coalesce(
                    max({{ target_column }}),
                    '1900-01-01'::timestamp_ntz(6)
                )
            )
            from {{ this }}
        )
    {% else %}
        (
            {{ source_expression }} > (
                select coalesce(max({{ target_column }}), '1900-01-01'::timestamp_ntz(6))
                from {{ this }}
            )
            or (
                {{ source_expression }} = (
                    select max({{ target_column }})
                    from {{ this }}
                )
                and {{ source_tie_breaker }} > (
                    select max({{ target_tie_breaker }})
                    from {{ this }}
                    where {{ target_column }} = (
                        select max({{ target_column }})
                        from {{ this }}
                    )
                )
            )
        )
    {% endif %}
{% endmacro %}

{% macro deduplicate_by_key(unique_key, order_column='created_at', tie_breaker_column=none) %}
    {#
      The row hash is a stable final tie-breaker for the current feeds, which
      expose no ingestion sequence. Prefer an immutable source sequence or
      updated_at column by passing tie_breaker_column when one becomes
      available. Identical rows remain interchangeable. The blocking
      source_ambiguous_duplicate_versions test prevents conflicting rows at
      the same key and watermark from being silently treated as "latest".
    #}
    qualify row_number() over (
        partition by {{ unique_key }}
        order by
            {{ order_column }} desc nulls last
            {% if tie_breaker_column is not none %}
            , {{ tie_breaker_column }} desc nulls last
            {% endif %}
            , hash(*) desc
    ) = 1
{% endmacro %}
