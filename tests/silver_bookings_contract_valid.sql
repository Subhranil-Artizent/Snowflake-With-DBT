{{ config(severity='error') }}

select b.*
from {{ ref('silver_bookings') }} as b
where not {{ canonical_booking_is_valid('b') }}
   or b.checkout_date != dateadd(day, b.nights_booked, b.booking_date)
   or b.total_amount != (
        b.booking_amount
        + coalesce(b.cleaning_fee, 0)
        + coalesce(b.service_fee, 0)
   )
   or b.is_cancelled != (b.booking_status = 'cancelled')
