{{ config(severity='error') }}

with source_quality_failures as (
    select
        'hosts' as source_name,
        cast(host_id as varchar) as record_key,
        'missing business key or created_at' as failure_reason
    from {{ source('staging', 'hosts') }}
    where host_id is null or created_at is null

    union all

    select
        'hosts',
        cast(host_id as varchar),
        'response_rate outside 0-100'
    from {{ source('staging', 'hosts') }}
    where response_rate is not null
      and (response_rate < 0 or response_rate > 100)

    union all

    select
        'listings',
        cast(listing_id as varchar),
        'missing business key, host_id, or created_at'
    from {{ source('staging', 'listings') }}
    where listing_id is null or host_id is null or created_at is null

    union all

    select
        'listings',
        cast(listing_id as varchar),
        'listing measures must be positive or non-negative'
    from {{ source('staging', 'listings') }}
    where coalesce(price_per_night, 0) <= 0
       or coalesce(accommodates, 0) <= 0
       or coalesce(bedrooms, -1) < 0
       or coalesce(bathrooms, -1) < 0

    union all

    select
        'bookings',
        cast(booking_id as varchar),
        'booking violates blocking source contract'
    from {{ source('staging', 'bookings') }} as b
    where not {{ source_booking_is_well_formed('b') }}
)

select *
from source_quality_failures
