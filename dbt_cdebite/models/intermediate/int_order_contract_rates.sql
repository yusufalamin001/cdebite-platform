with orders as (

    select * from {{ ref('stg_orders') }}

),

contracts as (

    select * from {{ ref('stg_restaurant_commission_contracts') }}

),

matched as (

    select
        o.order_id,
        c.contract_id,
        c.commission_pct,
        c.onboarding_fee,
        c.effective_from,
        c.effective_to,
        row_number() over (
            partition by o.order_id
            order by c.effective_from desc, c.contract_id desc
        ) as rn
    from orders o
    left join contracts c
        on o.restaurant_id = c.restaurant_id
       and cast(o.placed_at_utc as date) between c.effective_from and c.effective_to

),

final as (

    select
        order_id,
        contract_id,
        commission_pct,
        onboarding_fee,
        effective_from,
        effective_to
    from matched
    where rn = 1

)

select * from final
