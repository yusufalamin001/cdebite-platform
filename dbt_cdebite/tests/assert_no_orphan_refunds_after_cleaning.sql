select
    r.ticket_id,
    r.order_id
from {{ ref('stg_support_refunds_disputes') }} r
left join {{ ref('fct_orders') }} o
    on r.order_id = o.order_id
where o.order_id is null
