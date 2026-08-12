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
    {{ clean_text('host_name') }} as host_name,
    host_since,
    coalesce(is_superhost, false) as is_superhost,
    case
        when {{ valid_between('response_rate', 0, 100) }} then response_rate
        else null
    end as response_rate,
    created_at
from {{ ref('bronze_hosts') }}
where host_id is not null
  and {{ valid_between('response_rate', 0, 100, allow_null=true) }}
{% if is_incremental() %}
  and {{ incremental_watermark('created_at') }}
{% endif %}
{{ deduplicate_by_key('host_id') }}
