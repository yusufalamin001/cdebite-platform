with payments as (

    select * from {{ ref('stg_payments') }}

),

final as (

    select
        payment_id,
        order_id,
        payment_method,
        payment_status,
        amount,
        currency,
        provider_txn_ref,
        attempt_number,
        case when attempt_number > 1 then true else false end as is_retry,
        created_at_utc,
        updated_at_utc
    from payments

)

select * from final
