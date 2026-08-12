{{config(materialized='view')}}


select *
from AIRBNB.BRONZE.BRONZE_BOOKINGS

