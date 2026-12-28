with app_events as (

    select * from {{ ref('fct_app_events') }}

),

session_steps as (

    select
        session_id,
        max(city)                                                         as city,
        max(device_platform)                                              as device_platform,
        case when max(promo_code) is not null then true else false end    as used_promo,
        max(case when event_name = 'app_opened' then 1 else 0 end)        as did_app_opened,
        max(case when event_name = 'restaurant_viewed' then 1 else 0 end) as did_restaurant_viewed,
        max(case when event_name = 'item_added' then 1 else 0 end)        as did_item_added,
        max(case when event_name = 'checkout_started' then 1 else 0 end)  as did_checkout_started,
        max(case when event_name = 'order_placed' then 1 else 0 end)      as did_order_placed,
        avg(cart_value)                                                   as avg_cart_value
    from app_events
    group by session_id

),

final as (

    select
        city,
        device_platform,
        used_promo,
        count(*)                                                                     as total_sessions,
        sum(did_app_opened)                                                          as sessions_app_opened,
        sum(did_restaurant_viewed)                                                   as sessions_restaurant_viewed,
        sum(did_item_added)                                                          as sessions_item_added,
        sum(did_checkout_started)                                                    as sessions_checkout_started,
        sum(did_order_placed)                                                        as sessions_order_placed,
        round(100.0 * sum(did_restaurant_viewed) / nullif(count(*), 0), 2)           as restaurant_view_rate_pct,
        round(100.0 * sum(did_item_added) / nullif(count(*), 0), 2)                  as item_add_rate_pct,
        round(100.0 * sum(did_checkout_started) / nullif(count(*), 0), 2)            as checkout_start_rate_pct,
        round(100.0 * sum(did_order_placed) / nullif(count(*), 0), 2)                as order_placed_rate_pct,
        round(avg(avg_cart_value), 2)                                                as avg_cart_value_eur
    from session_steps
    group by city, device_platform, used_promo
    order by total_sessions desc

)

select * from final
