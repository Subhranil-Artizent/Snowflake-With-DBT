select
    'city_performance' as model_name,
    city_key as metric_key
from {{ ref('city_performance') }}
where booking_count < 0
   or confirmed_booking_count < 0
   or cancelled_booking_count < 0
   or confirmed_revenue < 0

union all

select
    'host_performance' as model_name,
    cast(host_id as varchar) as metric_key
from {{ ref('host_performance') }}
where listing_count < 0
   or booking_count < 0
   or confirmed_booking_count < 0
   or cancelled_booking_count < 0
   or confirmed_revenue < 0

union all

select
    'monthly_performance' as model_name,
    cast(booking_month as varchar) as metric_key
from {{ ref('monthly_performance') }}
where booking_count < 0
   or confirmed_booking_count < 0
   or cancelled_booking_count < 0
   or confirmed_revenue < 0
   or average_nights_booked < 0
