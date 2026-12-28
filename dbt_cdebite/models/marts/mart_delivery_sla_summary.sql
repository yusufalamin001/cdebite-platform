with orders as (

    select * from {{ ref('fct_orders') }}

),

prepared as (

    select
        city,
        cuisine_type,
        coalesce(vehicle_type, 'unassigned') as vehicle_type,
        placed_hour_lisbon,
        is_peak_hour_lisbon,
        order_status,
        is_delivered,
        is_late_delivery,
        accept_wait_mins,
        prep_duration_mins,
        transit_duration_mins,
        total_delivery_mins,
        courier_id,
        has_matched_shift,
        approved_refund_amount
    from orders

),

final as (

    select
        city,
        cuisine_type,
        vehicle_type,
        placed_hour_lisbon,
        is_peak_hour_lisbon,
        count(*)                                                                     as total_orders,
        sum(case when is_delivered then 1 else 0 end)                                as delivered_orders,
        sum(case when order_status = 'cancelled' then 1 else 0 end)                  as cancelled_orders,
        round(
            100.0 * sum(case when order_status = 'cancelled' then 1 else 0 end)
            / nullif(count(*), 0),
            2
        )                                                                            as cancellation_rate_pct,
        sum(case when is_late_delivery then 1 else 0 end)                            as late_deliveries,
        round(
            100.0 * sum(case when is_late_delivery then 1 else 0 end)
            / nullif(sum(case when is_delivered then 1 else 0 end), 0),
            2
        )                                                                            as late_delivery_rate_pct,
        round(avg(cast(accept_wait_mins as decimal(10, 2))), 2)                      as avg_accept_wait_mins,
        round(avg(cast(prep_duration_mins as decimal(10, 2))), 2)                    as avg_prep_mins,
        round(avg(cast(transit_duration_mins as decimal(10, 2))), 2)                 as avg_transit_mins,
        round(avg(cast(total_delivery_mins as decimal(10, 2))), 2)                   as avg_total_delivery_mins,
        sum(case when not has_matched_shift and courier_id is not null then 1 else 0 end) as orders_without_shift_match,
        round(sum(approved_refund_amount), 2)                                        as total_approved_refunds_eur
    from prepared
    group by city, cuisine_type, vehicle_type, placed_hour_lisbon, is_peak_hour_lisbon

)

select * from final
