{{ config(severity='error') }}

with expected as (
    select
        b.booking_id,
        b.listing_id,
        l.host_id,
        b.booking_date,
        b.checkout_date,
        b.nights_booked,
        b.booking_status,
        b.booking_amount,
        b.cleaning_fee,
        b.service_fee,
        b.total_amount as gross_amount,
        iff(b.is_cancelled, 0, b.total_amount) as confirmed_revenue,
        iff(b.is_cancelled, b.total_amount, 0) as cancelled_amount,
        b.created_at as source_created_at
    from {{ ref('silver_bookings') }} as b
    left join {{ ref('dim_listings') }} as l
      on b.listing_id = l.listing_id
), actual as (
    select *
    from {{ ref('fact_booking_operations') }}
)

select
    coalesce(e.booking_id, a.booking_id) as booking_id,
    iff(e.booking_id is null, 'UNEXPECTED_OPERATION_ROW', 'MISSING_OR_STALE_OPERATION_ROW') as failure_reason
from expected as e
full outer join actual as a
  on e.booking_id = a.booking_id
where e.booking_id is null
   or a.booking_id is null
   or e.listing_id is distinct from a.listing_id
   or e.host_id is distinct from a.host_id
   or e.booking_date is distinct from a.booking_date
   or e.checkout_date is distinct from a.checkout_date
   or e.nights_booked is distinct from a.nights_booked
   or e.booking_status is distinct from a.booking_status
   or e.booking_amount is distinct from a.booking_amount
   or e.cleaning_fee is distinct from a.cleaning_fee
   or e.service_fee is distinct from a.service_fee
   or e.gross_amount is distinct from a.gross_amount
   or e.confirmed_revenue is distinct from a.confirmed_revenue
   or e.cancelled_amount is distinct from a.cancelled_amount
   or e.source_created_at is distinct from a.source_created_at
