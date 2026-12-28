with order_items as (

    select * from {{ ref('stg_order_items') }}

),

orders as (

    select * from {{ ref('stg_orders') }}

),

final as (

    select
        oi.order_item_id,
        oi.order_id,
        o.restaurant_id,
        o.user_id,
        oi.item_name,
        oi.item_category,
        oi.quantity,
        oi.unit_price,
        oi.line_total,
        oi.created_at_utc
    from order_items oi
    left join orders o
        on oi.order_id = o.order_id

)

select * from final
