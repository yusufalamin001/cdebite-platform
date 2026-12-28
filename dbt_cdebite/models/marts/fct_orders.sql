with orders as (

    select * from {{ ref('stg_orders') }}

),

restaurants as (

    select * from {{ ref('dim_restaurants') }}

),

couriers as (

    select * from {{ ref('dim_couriers') }}

),

campaigns as (

    select * from {{ ref('dim_campaigns') }}

),

payments as (

    select * from {{ ref('int_payments_by_order') }}

),

refunds as (

    select * from {{ ref('int_refunds_by_order') }}

),

contracts as (

    select * from {{ ref('int_order_contract_rates') }}

),

courier_cost as (

    select * from {{ ref('int_order_courier_cost') }}

),

joined as (

    select
        o.order_id,
        o.user_id,
        o.restaurant_id,
        o.courier_id,
        r.city,
        r.cuisine_type,
        r.avg_prep_time_mins,
        c.vehicle_type,
        o.promo_code,
        cmp.campaign_promo_id,
        cmp.discount_type                                                        as promo_discount_type,
        o.order_status,
        case when o.order_status = 'delivered' then true else false end          as is_delivered,
        o.had_promo_code_grime,

        o.placed_at_utc,
        o.placed_at_lisbon,
        cast(o.placed_at_lisbon as date)                                         as placed_date_lisbon,
        cast(extract(hour from o.placed_at_lisbon) as integer)                   as placed_hour_lisbon,
        o.preparing_at_utc,
        o.picked_up_at_utc,
        o.delivered_at_utc,
        o.cancelled_at_utc,

        datediff(minute, o.placed_at_utc, o.preparing_at_utc)                    as accept_wait_mins,
        datediff(minute, o.preparing_at_utc, o.picked_up_at_utc)                 as prep_duration_mins,
        datediff(minute, o.picked_up_at_utc, o.delivered_at_utc)                 as transit_duration_mins,
        datediff(minute, o.placed_at_utc, o.delivered_at_utc)                    as total_delivery_mins,
        case
            when o.order_status = 'delivered'
             and datediff(minute, o.placed_at_utc, o.delivered_at_utc) > {{ var('late_delivery_threshold_mins', 60) }}
                then true
            else false
        end                                                                      as is_late_delivery,

        cc.shift_id,
        coalesce(cc.has_matched_shift, false)                                    as has_matched_shift,
        coalesce(cc.is_peak_hour_lisbon, false)                                  as is_peak_hour_lisbon,

        o.subtotal_amount,
        o.delivery_fee,
        o.discount_amount,
        o.total_amount,

        p.payment_attempt_count,
        p.failed_payment_attempts,
        p.has_succeeded_payment,
        p.winning_payment_method,
        p.latest_payment_status,
        p.settled_amount,

        ct.contract_id,
        ct.commission_pct,
        case
            when o.order_status = 'delivered' and ct.commission_pct is not null
                then round(o.subtotal_amount * ct.commission_pct / 100.0, 2)
            else cast(0 as decimal(10, 2))
        end                                                                      as commission_revenue,

        coalesce(rf.refund_ticket_count, 0)                                      as refund_ticket_count,
        coalesce(rf.approved_refund_amount, cast(0 as decimal(10, 2)))           as approved_refund_amount,
        coalesce(rf.pending_refund_amount, cast(0 as decimal(10, 2)))            as pending_refund_amount,

        case
            when o.order_status = 'delivered'
                then cast(
                    coalesce(cc.allocated_shift_base_cost, 0) + coalesce(cc.peak_bonus_cost, 0)
                    as decimal(10, 2)
                )
            else cast(0 as decimal(10, 2))
        end                                                                      as estimated_courier_cost,
        case
            when o.order_status = 'delivered' then o.delivery_fee
            else cast(0 as decimal(10, 2))
        end                                                                      as realized_delivery_fee,
        case
            when o.order_status = 'delivered' then o.discount_amount
            else cast(0 as decimal(10, 2))
        end                                                                      as realized_discount_amount
    from orders o
    left join restaurants r
        on o.restaurant_id = r.restaurant_id
    left join couriers c
        on o.courier_id = c.courier_id
    left join campaigns cmp
        on o.promo_code = cmp.promo_code
    left join payments p
        on o.order_id = p.order_id
    left join refunds rf
        on o.order_id = rf.order_id
    left join contracts ct
        on o.order_id = ct.order_id
    left join courier_cost cc
        on o.order_id = cc.order_id

),

final as (

    select
        order_id,
        user_id,
        restaurant_id,
        courier_id,
        city,
        cuisine_type,
        avg_prep_time_mins,
        vehicle_type,
        promo_code,
        campaign_promo_id,
        promo_discount_type,
        order_status,
        is_delivered,
        had_promo_code_grime,

        placed_at_utc,
        placed_at_lisbon,
        placed_date_lisbon,
        placed_hour_lisbon,
        preparing_at_utc,
        picked_up_at_utc,
        delivered_at_utc,
        cancelled_at_utc,

        accept_wait_mins,
        prep_duration_mins,
        transit_duration_mins,
        total_delivery_mins,
        is_late_delivery,

        shift_id,
        has_matched_shift,
        is_peak_hour_lisbon,

        subtotal_amount,
        delivery_fee,
        discount_amount,
        total_amount,

        payment_attempt_count,
        failed_payment_attempts,
        has_succeeded_payment,
        winning_payment_method,
        latest_payment_status,
        settled_amount,

        contract_id,
        commission_pct,
        commission_revenue,

        refund_ticket_count,
        approved_refund_amount,
        pending_refund_amount,

        estimated_courier_cost,
        cast(
            commission_revenue
            + realized_delivery_fee
            - realized_discount_amount
            - approved_refund_amount
            as decimal(10, 2)
        )                                                                        as contribution_margin_excl_courier,
        cast(
            commission_revenue
            + realized_delivery_fee
            - realized_discount_amount
            - approved_refund_amount
            - estimated_courier_cost
            as decimal(10, 2)
        )                                                                        as net_contribution_margin
    from joined

)

select * from final
