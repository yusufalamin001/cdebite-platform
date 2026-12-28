select
    order_id,
    placed_at_utc,
    preparing_at_utc,
    picked_up_at_utc,
    delivered_at_utc
from {{ ref('stg_orders') }}
where (delivered_at_utc is not null and delivered_at_utc < placed_at_utc)
   or (preparing_at_utc is not null and preparing_at_utc < placed_at_utc)
   or (picked_up_at_utc is not null and preparing_at_utc is not null and picked_up_at_utc < preparing_at_utc)
