with refunds as (

    select * from {{ ref('stg_support_refunds_disputes') }}

),

aggregated as (

    select
        order_id,
        count(*)                                                               as refund_ticket_count,
        sum(case when refund_status = 'approved' then refund_amount else 0 end) as approved_refund_amount,
        sum(case when refund_status = 'pending' then refund_amount else 0 end)  as pending_refund_amount,
        sum(refund_amount)                                                     as total_disputed_amount,
        sum(case when had_order_id_grime then 1 else 0 end)                    as cleaned_order_id_tickets
    from refunds
    group by order_id

)

select * from aggregated
