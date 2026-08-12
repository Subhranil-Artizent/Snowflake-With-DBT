{{ config(severity='warn') }}

-- Multiple source versions are expected and are ordered by created_at.
-- Exact duplicate rows are also harmless. Conflicting versions at the same
-- key and created_at are a blocking error in source_ambiguous_duplicate_versions.

with duplicate_keys as (
    select
        'hosts' as source_name,
        cast(host_id as varchar) as record_key,
        count(*) as duplicate_count
    from {{ source('staging', 'hosts') }}
    where host_id is not null
    group by host_id
    having count(*) > 1

    union all

    select
        'listings',
        cast(listing_id as varchar),
        count(*)
    from {{ source('staging', 'listings') }}
    where listing_id is not null
    group by listing_id
    having count(*) > 1

    union all

    select
        'bookings',
        cast(booking_id as varchar),
        count(*)
    from {{ source('staging', 'bookings') }}
    where booking_id is not null
    group by booking_id
    having count(*) > 1
)

select *
from duplicate_keys
