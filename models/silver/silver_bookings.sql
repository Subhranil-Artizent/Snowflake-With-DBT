{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='booking_id',
        on_schema_change='fail',
        contract={'enforced': true},
        table_format='iceberg',
        external_volume='SNOWFLAKE_MANAGED'
    )
}}

select
    booking_id,
    listing_id,
    booking_date,
    nights_booked,
    booking_amount,
    cleaning_fee,
    service_fee,
    {{ clean_text('booking_status', 'lower') }} as booking_status,
    {{ iceberg_timestamp("dateadd(day, nights_booked, booking_date)") }} as checkout_date,
    booking_amount
        + coalesce(cleaning_fee, 0)
        + coalesce(service_fee, 0) as total_amount,
    {{ clean_text('booking_status', 'lower') }} = 'cancelled' as is_cancelled,
    created_at
from {{ ref('bronze_bookings') }} as b
where {{ canonical_booking_is_valid('b') }}
{% if is_incremental() %}
  and {{ incremental_watermark('b.created_at') }}
{% endif %}
{{ deduplicate_by_key('b.booking_id', order_column='b.created_at') }}
