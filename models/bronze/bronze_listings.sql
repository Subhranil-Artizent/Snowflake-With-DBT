{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='listing_id',
        on_schema_change='sync_all_columns',
        table_format='iceberg',
        external_volume='SNOWFLAKE_MANAGED'
    )
}}

select
    listing_id,
    host_id,
    property_type,
    room_type,
    city,
    country,
    accommodates,
    bedrooms,
    bathrooms,
    price_per_night,
    {{ iceberg_timestamp('created_at') }} as created_at
from {{ source('staging', 'listings') }}

{% if is_incremental() %}
where {{ incremental_watermark("cast(created_at as timestamp_ntz(6))") }}
{% endif %}
{{ deduplicate_by_key('listing_id') }}
