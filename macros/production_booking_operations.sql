{# Production macros for booking controls and generated audit columns. #}

{% macro booking_operations_quality_reason(alias='b') %}
    case
        when {{ alias }}.booking_id is null then 'MISSING_BOOKING_ID'
        when {{ alias }}.listing_id is null then 'MISSING_LISTING_ID'
        when {{ alias }}.host_id is null then 'MISSING_HOST_DIMENSION'
        when {{ alias }}.booking_date is null then 'MISSING_BOOKING_DATE'
        when {{ alias }}.checkout_date is null
          or {{ alias }}.checkout_date != dateadd(day, {{ alias }}.nights_booked, {{ alias }}.booking_date)
            then 'INVALID_CHECKOUT_DATE'
        when {{ alias }}.nights_booked is null or {{ alias }}.nights_booked <= 1
            then 'INVALID_NIGHTS_BOOKED'
        when {{ alias }}.booking_status not in ('confirmed', 'cancelled')
            then 'INVALID_BOOKING_STATUS'
        when {{ alias }}.booking_amount is null or {{ alias }}.booking_amount < 0
            then 'INVALID_BOOKING_AMOUNT'
        when coalesce({{ alias }}.cleaning_fee, 0) < 0
            then 'INVALID_CLEANING_FEE'
        when coalesce({{ alias }}.service_fee, 0) < 0
            then 'INVALID_SERVICE_FEE'
        when {{ alias }}.total_amount != (
            {{ alias }}.booking_amount
            + coalesce({{ alias }}.cleaning_fee, 0)
            + coalesce({{ alias }}.service_fee, 0)
        ) then 'INVALID_TOTAL_AMOUNT'
        else null
    end
{% endmacro %}

{% macro render_audit_columns(alias='b') %}
    {%- set audit_columns = [
        {'expression': "'AIRBNB'", 'alias': 'source_system'},
        {'expression': "cast(current_timestamp() as timestamp_ntz(6))", 'alias': 'dbt_loaded_at'},
        {'expression': "'" ~ invocation_id ~ "'", 'alias': 'dbt_invocation_id'}
    ] -%}
    {% for column in audit_columns %}
        {{ column.expression }} as {{ column.alias }}{% if not loop.last %},{% endif %}
    {% endfor %}
{% endmacro %}
