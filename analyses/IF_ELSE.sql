{%set flag = 2%}
------jinja
SELECT * FROM {{ ref('bronze_bookings') }}
{%if flag == 1%}
    WHERE NIGHTS_BOOKED > 1
{%else%}
    WHERE NIGHTS_BOOKED = 1
{%endif%}