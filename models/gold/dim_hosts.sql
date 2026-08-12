select
    host_id,
    host_name,
    host_since,
    is_superhost,
    response_rate,
    created_at
from {{ ref('silver_hosts') }}
{{ deduplicate_by_key('host_id') }}
