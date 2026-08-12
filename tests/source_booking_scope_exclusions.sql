{{ config(severity='warn') }}

-- These rows are valid source records but deliberately outside the analytical
-- serving scope. Keeping this separate from source_tests prevents expected
-- one-night stays from masking structural contract failures.
select
    cast(b.booking_id as varchar) as record_key,
    'one-night stay is outside canonical Silver serving scope' as exclusion_reason
from {{ source('staging', 'bookings') }} as b
where {{ source_booking_is_well_formed('b') }}
  and not {{ canonical_booking_is_valid('b') }}
