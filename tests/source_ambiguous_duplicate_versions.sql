{{ config(severity='error') }}

-- Multiple versions are supported when created_at orders them. Conflicting
-- payloads at the same key and watermark are not: hash ordering is stable but
-- cannot establish which version is newer.
with ambiguous_versions as (
    select
        'hosts' as source_name,
        cast(host_id as varchar) as record_key,
        cast(created_at as timestamp_ntz(6)) as source_watermark,
        count(*) as row_count,
        count(distinct hash(
            host_id, host_name, host_since, is_superhost, response_rate, created_at
        )) as payload_version_count
    from {{ source('staging', 'hosts') }}
    where host_id is not null and created_at is not null
    group by host_id, cast(created_at as timestamp_ntz(6))
    having count(distinct hash(
        host_id, host_name, host_since, is_superhost, response_rate, created_at
    )) > 1

    union all

    select
        'listings',
        cast(listing_id as varchar),
        cast(created_at as timestamp_ntz(6)),
        count(*),
        count(distinct hash(
            listing_id, host_id, property_type, room_type, city, country,
            accommodates, bedrooms, bathrooms, price_per_night, created_at
        ))
    from {{ source('staging', 'listings') }}
    where listing_id is not null and created_at is not null
    group by listing_id, cast(created_at as timestamp_ntz(6))
    having count(distinct hash(
        listing_id, host_id, property_type, room_type, city, country,
        accommodates, bedrooms, bathrooms, price_per_night, created_at
    )) > 1

    union all

    select
        'bookings',
        cast(booking_id as varchar),
        cast(created_at as timestamp_ntz(6)),
        count(*),
        count(distinct hash(
            booking_id, listing_id, booking_date, nights_booked,
            booking_amount, cleaning_fee, service_fee, booking_status,
            created_at
        ))
    from {{ source('staging', 'bookings') }}
    where booking_id is not null and created_at is not null
    group by booking_id, cast(created_at as timestamp_ntz(6))
    having count(distinct hash(
        booking_id, listing_id, booking_date, nights_booked,
        booking_amount, cleaning_fee, service_fee, booking_status,
        created_at
    )) > 1
)

select *
from ambiguous_versions
