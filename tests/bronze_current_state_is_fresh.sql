{{ config(severity='error') }}

-- Detect a per-key source version that fell outside the bounded global
-- watermark window. The safe recovery is a scoped, controlled full refresh.
with source_latest as (
    select
        'hosts' as source_name,
        cast(host_id as varchar) as record_key,
        max(cast(created_at as timestamp_ntz(6))) as latest_source_created_at
    from {{ source('staging', 'hosts') }}
    where host_id is not null and created_at is not null
    group by host_id

    union all

    select
        'listings',
        cast(listing_id as varchar),
        max(cast(created_at as timestamp_ntz(6)))
    from {{ source('staging', 'listings') }}
    where listing_id is not null and created_at is not null
    group by listing_id

    union all

    select
        'bookings',
        cast(booking_id as varchar),
        max(cast(created_at as timestamp_ntz(6)))
    from {{ source('staging', 'bookings') }}
    where booking_id is not null and created_at is not null
    group by booking_id
), bronze_current as (
    select 'hosts' as source_name, cast(host_id as varchar) as record_key, created_at
    from {{ ref('bronze_hosts') }}

    union all

    select 'listings', cast(listing_id as varchar), created_at
    from {{ ref('bronze_listings') }}

    union all

    select 'bookings', cast(booking_id as varchar), created_at
    from {{ ref('bronze_bookings') }}
)

select
    s.source_name,
    s.record_key,
    s.latest_source_created_at,
    b.created_at as bronze_created_at
from source_latest as s
left join bronze_current as b
  on s.source_name = b.source_name
 and s.record_key = b.record_key
where b.record_key is null
   or b.created_at is distinct from s.latest_source_created_at
