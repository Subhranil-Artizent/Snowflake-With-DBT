{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='booking_id',
        on_schema_change='fail',
        table_format='iceberg',
        external_volume='SNOWFLAKE_MANAGED'
    )
}}

select
    b.booking_id,
    b.listing_id,
    h.host_id,
    d.date_key as booking_date_key,
    b.booking_date,
    b.checkout_date,
    b.nights_booked,
    b.booking_amount,
    b.cleaning_fee,
    b.service_fee,
    b.total_amount,
    {{ safe_divide('b.total_amount', 'b.nights_booked') }} as amount_per_night,
    b.booking_status,
    b.is_cancelled,
    iff(b.is_cancelled, 0, b.total_amount) as confirmed_revenue,
    iff(b.is_cancelled, b.total_amount, 0) as cancelled_amount,
    b.nights_booked > 7 as is_long_stay,
    b.created_at
from {{ ref('silver_bookings') }} as b
inner join {{ ref('dim_listings') }} as l
    on b.listing_id = l.listing_id
inner join {{ ref('dim_hosts') }} as h
    on l.host_id = h.host_id
inner join {{ ref('dim_date') }} as d
    on cast(b.booking_date as date) = d.date_key
where b.booking_id is not null
{% if is_incremental() %}
  and {{ incremental_watermark('b.created_at') }}
{% endif %}
