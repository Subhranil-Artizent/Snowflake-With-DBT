-- The explicit refs preserve dbt DAG ordering while execution-time SQL
-- configuration is loaded from AIRBNB.CONTROL.PIPELINE_METADATA.
-- depends_on: {{ ref('pipeline_metadata') }}
-- depends_on: {{ ref('fact_bookings') }}
-- depends_on: {{ ref('dim_listings') }}
-- depends_on: {{ ref('dim_hosts') }}
-- depends_on: {{ ref('dim_date') }}
{{ generate_gold_model('monthly_performance') }}
