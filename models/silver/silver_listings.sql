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
    {{ clean_text('property_type', 'initcap') }} as property_type,
    {{ clean_text('room_type', 'initcap') }} as room_type,
    {{ clean_text('city', 'initcap') }} as city,
    {{ clean_text('country', 'upper') }} as country,
    accommodates,
    bedrooms,
    bathrooms,
    price_per_night,
    {{ safe_divide('price_per_night', 'accommodates') }} as price_per_guest,
    created_at
from {{ ref('bronze_listings') }}
where listing_id is not null
  and host_id is not null
  and price_per_night > 0
  and accommodates > 0
  and bedrooms >= 0
  and bathrooms >= 0
{% if is_incremental() %}
  and {{ incremental_watermark('created_at') }}
{% endif %}
{{ deduplicate_by_key('listing_id') }}
