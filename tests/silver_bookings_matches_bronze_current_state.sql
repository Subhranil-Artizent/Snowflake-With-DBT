{{ config(severity='error') }}

-- A merge cannot delete a previously valid row when its latest Bronze version
-- becomes invalid. This full reconciliation catches that stale row, as well as
-- missed late arrivals, and forces an explicit full-refresh recovery.
with expected as (
    select
        b.booking_id,
        b.listing_id,
        b.booking_date,
        b.nights_booked,
        b.booking_amount,
        b.cleaning_fee,
        b.service_fee,
        lower(trim(b.booking_status)) as booking_status,
        cast(dateadd(day, b.nights_booked, b.booking_date) as timestamp_ntz(6)) as checkout_date,
        b.booking_amount
            + coalesce(b.cleaning_fee, 0)
            + coalesce(b.service_fee, 0) as total_amount,
        lower(trim(b.booking_status)) = 'cancelled' as is_cancelled,
        b.created_at
    from {{ ref('bronze_bookings') }} as b
    where {{ canonical_booking_is_valid('b') }}
), actual as (
    select *
    from {{ ref('silver_bookings') }}
)

select
    coalesce(e.booking_id, a.booking_id) as booking_id,
    iff(e.booking_id is null, 'UNEXPECTED_SILVER_ROW', 'MISSING_OR_STALE_SILVER_ROW') as failure_reason
from expected as e
full outer join actual as a
  on e.booking_id = a.booking_id
where e.booking_id is null
   or a.booking_id is null
   or e.listing_id is distinct from a.listing_id
   or e.booking_date is distinct from a.booking_date
   or e.nights_booked is distinct from a.nights_booked
   or e.booking_amount is distinct from a.booking_amount
   or e.cleaning_fee is distinct from a.cleaning_fee
   or e.service_fee is distinct from a.service_fee
   or e.booking_status is distinct from a.booking_status
   or e.checkout_date is distinct from a.checkout_date
   or e.total_amount is distinct from a.total_amount
   or e.is_cancelled is distinct from a.is_cancelled
   or e.created_at is distinct from a.created_at
