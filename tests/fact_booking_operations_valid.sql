{{ config(severity='error') }}

select *
from {{ ref('fact_booking_operations') }}
where quality_status != 'VALID'
   or quality_reason is not null
   or booking_id is null
   or listing_id is null
   or host_id is null
   or booking_date is null
   or checkout_date != dateadd(day, nights_booked, booking_date)
   or nights_booked <= 1
   or booking_status not in ('confirmed', 'cancelled')
   or booking_amount < 0
   or coalesce(cleaning_fee, 0) < 0
   or coalesce(service_fee, 0) < 0
   or gross_amount != (
        booking_amount
        + coalesce(cleaning_fee, 0)
        + coalesce(service_fee, 0)
   )
   or confirmed_revenue != iff(booking_status = 'cancelled', 0, gross_amount)
   or cancelled_amount != iff(booking_status = 'cancelled', gross_amount, 0)
