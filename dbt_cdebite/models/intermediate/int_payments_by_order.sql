with payments as (

    select * from {{ ref('stg_payments') }}

),

latest as (

    select
        order_id,
        payment_status as latest_payment_status,
        payment_method as latest_payment_method,
        row_number() over (
            partition by order_id
            order by attempt_number desc, updated_at_utc desc, payment_id desc
        ) as rn
    from payments

),

aggregated as (

    select
        order_id,
        count(*)                                                              as payment_attempt_count,
        sum(case when payment_status = 'failed' then 1 else 0 end)            as failed_payment_attempts,
        sum(case when payment_status = 'succeeded' then 1 else 0 end)         as succeeded_payment_count,
        sum(case when payment_status = 'succeeded' then amount else 0 end)    as settled_amount,
        max(case when payment_status = 'succeeded' then payment_method end)   as winning_payment_method
    from payments
    group by order_id

),

final as (

    select
        a.order_id,
        a.payment_attempt_count,
        a.failed_payment_attempts,
        a.succeeded_payment_count,
        a.settled_amount,
        a.winning_payment_method,
        l.latest_payment_status,
        l.latest_payment_method,
        case when a.succeeded_payment_count > 0 then true else false end as has_succeeded_payment
    from aggregated a
    left join latest l
        on a.order_id = l.order_id
       and l.rn = 1

)

select * from final
