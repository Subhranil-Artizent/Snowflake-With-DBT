select
    booking_id
from {{ ref('fact_bookings') }}
where checkout_date != dateadd(day, nights_booked, booking_date)
   or total_amount != (
        booking_amount
        + coalesce(cleaning_fee, 0)
        + coalesce(service_fee, 0)
   )
   or abs(
        amount_per_night
        - round(total_amount / nullif(nights_booked, 0), 2)
   ) > 0.01
   or is_cancelled != (booking_status = 'cancelled')
   or confirmed_revenue != iff(is_cancelled, 0, total_amount)
   or cancelled_amount != iff(is_cancelled, total_amount, 0)
   or is_long_stay != (nights_booked > 7)
