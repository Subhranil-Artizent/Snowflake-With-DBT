{% macro load_gold_model_metadata(model_name) %}

    {% set fallback_pipeline = var('gold_pipeline', {}) %}

    {% if model_name not in fallback_pipeline %}
        {{ exceptions.raise_compiler_error(
            "Parse-time metadata was not found for Gold model '" ~ model_name ~ "'."
        ) }}
    {% endif %}

    {% set fallback_metadata = fallback_pipeline[model_name] %}

    {#
      dbt parses the project before it executes SQL. During parsing, the YAML
      configuration supplies ref() dependencies. During execution, the active
      configuration is loaded from the Snowflake control table.
    #}
    {% if not execute %}
        {{ return(fallback_metadata) }}
    {% endif %}

    {% set control = var('metadata_control', {}) %}
    {% set control_database = control.get('database', target.database) %}
    {% set control_schema = control.get('schema', 'CONTROL') %}
    {% set control_table = control.get('table', 'PIPELINE_METADATA') %}

    {% set metadata_relation = adapter.get_relation(
        database=control_database,
        schema=control_schema,
        identifier=control_table
    ) %}

    {% if metadata_relation is none %}
        {{ exceptions.raise_compiler_error(
            "Snowflake metadata table "
            ~ control_database ~ "." ~ control_schema ~ "." ~ control_table
            ~ " was not found. Run dbt build --select pipeline_metadata first."
        ) }}
    {% endif %}

    {% set escaped_model_name = model_name | replace("'", "''") %}

    {% set metadata_query %}
        with selected_metadata as (
            select
                *,
                concat_ws(
                    ' ',
                    coalesce(to_json(select_columns), ''),
                    coalesce(to_json(joins), ''),
                    coalesce(to_json(filters), ''),
                    coalesce(to_json(group_by_columns), ''),
                    coalesce(having_clause, '')
                ) as configured_sql
            from {{ metadata_relation }}
            where lower(model_name) = lower('{{ escaped_model_name }}')
              and is_active = true
        )

        select
            to_json(
                object_construct_keep_null(
                    'base_model', base_model,
                    'base_alias', base_alias,
                    'select_columns', select_columns,
                    'joins', joins,
                    'filters', filters,
                    'group_by', group_by_columns,
                    'having', having_clause
                )
            ) as metadata_json,
            (
                base_model is not null
                and trim(base_model) != ''
                and typeof(select_columns) = 'ARRAY'
                and array_size(select_columns) > 0
                and typeof(joins) = 'ARRAY'
                and typeof(filters) = 'ARRAY'
                and typeof(group_by_columns) = 'ARRAY'
            ) as configuration_is_valid,
            not (
                contains(configured_sql, ';')
                or contains(configured_sql, '--')
                or contains(configured_sql, '/*')
                or contains(configured_sql, '*/')
                or regexp_like(
                    configured_sql,
                    '(^|[^A-Z_])(DROP|ALTER|TRUNCATE|DELETE|INSERT|UPDATE|MERGE|CALL|GRANT|REVOKE)([^A-Z_]|$)',
                    'i'
                )
            ) as sql_is_safe
        from selected_metadata
    {% endset %}

    {% set metadata_result = run_query(metadata_query) %}

    {% if metadata_result is none %}
        {{ exceptions.raise_compiler_error(
            "Snowflake metadata query returned no result for Gold model '"
            ~ model_name ~ "'."
        ) }}
    {% endif %}

    {% set row_count = metadata_result.rows | length %}

    {% if row_count == 0 %}
        {{ exceptions.raise_compiler_error(
            "No active Snowflake metadata record was found for Gold model '"
            ~ model_name ~ "'."
        ) }}
    {% elif row_count > 1 %}
        {{ exceptions.raise_compiler_error(
            "Multiple active Snowflake metadata records were found for Gold model '"
            ~ model_name ~ "'. MODEL_NAME must be unique."
        ) }}
    {% endif %}

    {% set configuration_is_valid = metadata_result.columns[1].values()[0] %}
    {% set sql_is_safe = metadata_result.columns[2].values()[0] %}

    {% if not configuration_is_valid %}
        {{ exceptions.raise_compiler_error(
            "Snowflake metadata structure is invalid for Gold model '"
            ~ model_name
            ~ "'. Check BASE_MODEL, SELECT_COLUMNS, JOINS, FILTERS, and GROUP_BY_COLUMNS."
        ) }}
    {% endif %}

    {% if not sql_is_safe %}
        {{ exceptions.raise_compiler_error(
            "Snowflake metadata contains a prohibited SQL token for Gold model '"
            ~ model_name ~ "'."
        ) }}
    {% endif %}

    {% set metadata_json = metadata_result.columns[0].values()[0] %}
    {% set metadata = fromjson(metadata_json) %}

    {% if metadata is none %}
        {{ exceptions.raise_compiler_error(
            "Snowflake metadata contains invalid JSON for Gold model '"
            ~ model_name ~ "'."
        ) }}
    {% endif %}

    {% do log(
        "Using Snowflake control metadata from " ~ metadata_relation
        ~ " for Gold model '" ~ model_name ~ "'.",
        info=true
    ) %}

    {{ return(metadata) }}

{% endmacro %}