{{ config(severity='error') }}

-- The source has no tombstone. Fail visibly if an authoritative staging key
-- disappears while an incremental Bronze row remains, rather than silently
-- serving a deleted entity forever.
with retained_after_source_delete as (
    select 'hosts' as source_name, cast(b.host_id as varchar) as record_key
    from {{ ref('bronze_hosts') }} as b
    left join {{ source('staging', 'hosts') }} as s
      on b.host_id = s.host_id
    where s.host_id is null

    union all

    select 'listings', cast(b.listing_id as varchar)
    from {{ ref('bronze_listings') }} as b
    left join {{ source('staging', 'listings') }} as s
      on b.listing_id = s.listing_id
    where s.listing_id is null

    union all

    select 'bookings', cast(b.booking_id as varchar)
    from {{ ref('bronze_bookings') }} as b
    left join {{ source('staging', 'bookings') }} as s
      on b.booking_id = s.booking_id
    where s.booking_id is null
)

select *
from retained_after_source_delete
