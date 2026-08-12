with date_bounds as (
    select
        min(cast(booking_date as date)) as minimum_date,
        max(cast(booking_date as date)) as maximum_date
    from {{ ref('silver_bookings') }}
),

generated_numbers as (
    select
        row_number() over (order by seq4()) - 1 as day_offset
    from table(generator(rowcount => 10000))
),

date_spine as (
    select
        dateadd(day, n.day_offset, b.minimum_date)::date as date_key,
        b.maximum_date
    from date_bounds as b
    cross join generated_numbers as n
)

select
    date_key,
    date_trunc('month', date_key)::date as month_start_date,
    date_part('year', date_key) as calendar_year,
    date_part('quarter', date_key) as calendar_quarter,
    date_part('month', date_key) as month_number,
    trim(to_char(date_key, 'Month')) as month_name,
    date_part('weekiso', date_key) as week_of_year,
    date_part('day', date_key) as day_of_month,
    trim(to_char(date_key, 'Day')) as day_name,
    date_part('dayofweekiso', date_key) in (6, 7) as is_weekend
from date_spine
where date_key <= maximum_date
