select
    listing_id,
    host_id,
    property_type,
    room_type,
    city,
    country,
    accommodates,
    bedrooms,
    bathrooms,
    price_per_night,
    price_per_guest,
    created_at
from {{ ref('silver_listings') }}
{{ deduplicate_by_key('listing_id') }}
