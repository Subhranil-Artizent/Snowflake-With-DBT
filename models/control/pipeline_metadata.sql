{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='model_name',
        on_schema_change='sync_all_columns',
        tags=['metadata', 'control']
    )
}}

{% set pipeline = var('gold_pipeline', {}) %}

{% if pipeline | length == 0 %}
    {{ exceptions.raise_compiler_error(
        "The gold_pipeline variable is empty; PIPELINE_METADATA cannot be generated."
    ) }}
{% endif %}

with metadata_rows as (

    {% for model_name, metadata in pipeline.items() %}

    select
        'gold_pipeline'::varchar as pipeline_name,
        '{{ model_name | replace("'", "''") }}'::varchar as model_name,
        '{{ target.database | replace("'", "''") }}'::varchar as target_database,
        'GOLD'::varchar as target_schema,
        '{{ model_name | upper | replace("'", "''") }}'::varchar as target_table,
        '{{ metadata["base_model"] | replace("'", "''") }}'::varchar as base_model,
        '{{ metadata.get("base_alias", "base") | replace("'", "''") }}'::varchar as base_alias,
        'table'::varchar as materialization,
        'iceberg'::varchar as table_format,
        parse_json($${{ metadata.get('select_columns', []) | tojson }}$$) as select_columns,
        parse_json($${{ metadata.get('joins', []) | tojson }}$$) as joins,
        parse_json($${{ metadata.get('filters', []) | tojson }}$$) as filters,
        parse_json($${{ metadata.get('group_by', []) | tojson }}$$) as group_by_columns,
        {% if metadata.get('having') %}
        '{{ metadata['having'] | replace("'", "''") }}'::varchar as having_clause,
        {% else %}
        null::varchar as having_clause,
        {% endif %}
        true::boolean as is_active,
        'Snowflake control; bootstrapped from dbt_project.yml'::varchar as metadata_source,
        parse_json($${{ metadata | tojson }}$$) as full_configuration,
        current_timestamp()::timestamp_ltz as metadata_loaded_at

    {% if not loop.last %}
    union all
    {% endif %}

    {% endfor %}
)

select *
from metadata_rows

{#
  On normal runs, insert only missing model records. Existing Snowflake rows
  are intentionally preserved because they are the runtime source of truth.
  A deliberate --full-refresh resets the table from dbt_project.yml.
#}
{% if is_incremental() %}
where lower(model_name) not in (
    select lower(model_name)
    from {{ this }}
)
{% endif %}