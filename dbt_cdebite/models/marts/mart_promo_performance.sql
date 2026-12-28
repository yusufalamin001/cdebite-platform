with orders as (

    select * from {{ ref('fct_orders') }}

),

user_orders as (

    select
        order_id,
        user_id,
        coalesce(promo_code, 'NO_PROMO')                                         as promo_code,
        campaign_promo_id,
        promo_discount_type,
        order_status,
        is_delivered,
        subtotal_amount,
        discount_amount,
        total_amount,
        net_contribution_margin,
        contribution_margin_excl_courier,
        row_number() over (partition by user_id order by placed_at_utc, order_id) as user_order_seq,
        count(*) over (partition by user_id)                                     as user_total_orders
    from orders

),

final as (

    select
        promo_code,
        max(campaign_promo_id)                                                   as campaign_promo_id,
        max(promo_discount_type)                                                 as discount_type,
        count(*)                                                                 as total_orders,
        sum(case when is_delivered then 1 else 0 end)                            as delivered_orders,
        sum(case when order_status = 'cancelled' then 1 else 0 end)              as cancelled_orders,
        count(distinct user_id)                                                  as unique_users,
        count(distinct case when user_total_orders > 1 then user_id end)         as repeat_users,
        round(
            100.0 * count(distinct case when user_total_orders > 1 then user_id end)
            / nullif(count(distinct user_id), 0),
            2
        )                                                                        as repeat_user_rate_pct,
        sum(case when user_order_seq = 1 then 1 else 0 end)                      as first_time_orders,
        round(sum(subtotal_amount), 2)                                           as gross_subtotal_eur,
        round(sum(discount_amount), 2)                                           as total_discount_eur,
        round(avg(discount_amount), 2)                                           as avg_discount_eur,
        round(avg(total_amount), 2)                                              as avg_order_value_eur,
        round(sum(contribution_margin_excl_courier), 2)                          as total_margin_excl_courier_eur,
        round(sum(net_contribution_margin), 2)                                   as total_net_contribution_margin_eur,
        round(avg(case when is_delivered then net_contribution_margin end), 2)   as avg_delivered_net_margin_eur
    from user_orders
    group by promo_code
    order by total_orders desc

)

select * from final
