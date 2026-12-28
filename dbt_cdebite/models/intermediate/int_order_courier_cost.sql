with orders as (

    select * from {{ ref('stg_orders') }}

),

shifts as (

    select * from {{ ref('stg_courier_shifts_incentives') }}

),

order_shift_match as (

    select
        o.order_id,
        s.shift_id,
        s.shift_duration_hours,
        s.base_hourly_rate,
        s.peak_bonus_per_order,
        cast(s.shift_duration_hours * s.base_hourly_rate as decimal(10, 2)) as shift_base_pay,
        case
            when extract(hour from o.placed_at_lisbon) between 12 and 14
              or extract(hour from o.placed_at_lisbon) between 19 and 21
                then true
            else false
        end                                                                 as is_peak_hour_lisbon,
        row_number() over (
            partition by o.order_id
            order by s.shift_start_utc desc, s.shift_id desc
        )                                                                   as rn
    from orders o
    left join shifts s
        on o.courier_id = s.courier_id
       and coalesce(o.picked_up_at_utc, o.placed_at_utc)
           between s.shift_start_utc and s.shift_end_utc

),

deduped as (

    select *
    from order_shift_match
    where rn = 1

),

shift_volume as (

    select
        shift_id,
        count(*) as orders_in_shift
    from deduped
    where shift_id is not null
    group by shift_id

),

final as (

    select
        d.order_id,
        d.shift_id,
        case when d.shift_id is not null then true else false end as has_matched_shift,
        d.is_peak_hour_lisbon,
        v.orders_in_shift,
        case
            when d.shift_id is not null and v.orders_in_shift > 0
                then round(d.shift_base_pay / cast(v.orders_in_shift as decimal(10, 2)), 2)
            else cast(0 as decimal(10, 2))
        end                                                       as allocated_shift_base_cost,
        case
            when d.shift_id is not null and d.is_peak_hour_lisbon
                then d.peak_bonus_per_order
            else cast(0 as decimal(10, 2))
        end                                                       as peak_bonus_cost
    from deduped d
    left join shift_volume v
        on d.shift_id = v.shift_id

)

select * from final
