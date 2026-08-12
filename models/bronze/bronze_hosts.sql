{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='host_id',
        on_schema_change='sync_all_columns',
        table_format='iceberg',
        external_volume='SNOWFLAKE_MANAGED'
    )
}}

select
    host_id,
    host_name,
    host_since,
    is_superhost,
    response_rate,
    {{ iceberg_timestamp('created_at') }} as created_at
from {{ source('staging', 'hosts') }}

{% if is_incremental() %}
where {{ incremental_watermark("cast(created_at as timestamp_ntz(6))") }}
{% endif %}
{{ deduplicate_by_key('host_id') }}
