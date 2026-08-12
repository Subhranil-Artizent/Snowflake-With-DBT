{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='booking_id',
        on_schema_change='sync_all_columns',
        table_format='iceberg',
        external_volume='SNOWFLAKE_MANAGED'
    )
}}

select
    booking_id,
    listing_id,
    {{ iceberg_timestamp('booking_date') }} as booking_date,
    nights_booked,
    booking_amount,
    cleaning_fee,
    service_fee,
    booking_status,
    {{ iceberg_timestamp('created_at') }} as created_at
from {{ source('staging', 'bookings') }}

{% if is_incremental() %}
where {{ incremental_watermark("cast(created_at as timestamp_ntz(6))") }}
{% endif %}
{{ deduplicate_by_key('booking_id') }}
