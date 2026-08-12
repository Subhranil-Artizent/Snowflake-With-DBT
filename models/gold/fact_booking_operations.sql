{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='booking_id',
        on_schema_change='fail',
        contract={'enforced': true},
        merge_update_columns=[
            'listing_id', 'host_id', 'booking_date', 'checkout_date',
            'nights_booked', 'booking_status', 'booking_amount',
            'cleaning_fee', 'service_fee', 'gross_amount',
            'confirmed_revenue', 'cancelled_amount', 'quality_status',
            'quality_reason', 'source_created_at', 'source_system',
            'dbt_loaded_at', 'dbt_invocation_id'
        ],
        table_format='iceberg',
        external_volume='SNOWFLAKE_MANAGED',
        tags=['production', 'booking', 'reconciliation']
    )
}}

with source_rows as (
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
        b.total_amount,
        b.is_cancelled,
        b.created_at as source_created_at
    from {{ ref('silver_bookings') }} b
    left join {{ ref('dim_listings') }} l
      on b.listing_id = l.listing_id
    {% if is_incremental() %}
    where {{ incremental_watermark('b.created_at', target_column='source_created_at') }}
    {% endif %}
), deduplicated as (
    select *
    from source_rows
    {{ deduplicate_by_key('booking_id', order_column='source_created_at') }}
), enriched as (
    select
        d.*,
        {{ booking_operations_quality_reason('d') }} as quality_reason
    from deduplicated d
), final as (
    select
        booking_id,
        listing_id,
        host_id,
        booking_date,
        checkout_date,
        nights_booked,
        booking_status,
        booking_amount,
        cleaning_fee,
        service_fee,
        total_amount as gross_amount,
        iff(is_cancelled, 0, total_amount) as confirmed_revenue,
        iff(is_cancelled, total_amount, 0) as cancelled_amount,
        iff(quality_reason is null, 'VALID', 'REJECTED') as quality_status,
        quality_reason,
        source_created_at,
        {{ render_audit_columns() }}
    from enriched
)
select * from final
