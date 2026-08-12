with ordered_dates as (
    select
        date_key,
        lag(date_key) over (order by date_key) as previous_date
    from {{ ref('dim_date') }}
)

select
    date_key
from ordered_dates
where previous_date is not null
  and datediff(day, previous_date, date_key) != 1
