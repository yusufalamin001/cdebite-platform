with raw_gps_pings as (

    select * from {{ source('raw_data', 'driver_gps_pings') }}

),

stg_gps_pings as (

    select * from {{ ref('stg_driver_gps_pings') }}

),

refunds as (

    select * from {{ ref('stg_support_refunds_disputes') }}

),

orders as (

    select * from {{ ref('stg_orders') }}

),

payments as (

    select * from {{ ref('stg_payments') }}

),

fct_orders as (

    select * from {{ ref('fct_orders') }}

),

final as (

    select
        cast('gps_duplicate_pings_removed' as varchar(64))                                          as check_name,
        (select count(*) from raw_gps_pings) - (select count(*) from stg_gps_pings)                 as metric_value,
        cast('Duplicate ping_id retries deduplicated in stg_driver_gps_pings' as varchar(128))      as notes

    union all

    select
        'refund_order_ids_repaired',
        count(*),
        'Leading # / uppercase UUIDs cleaned in stg_support_refunds_disputes'
    from refunds
    where had_order_id_grime

    union all

    select
        'refund_orphans_after_cleaning',
        count(*),
        'Refund tickets still unmatched to orders after ID normalization'
    from refunds r
    left join orders o
        on r.order_id = o.order_id
    where o.order_id is null

    union all

    select
        'order_promo_codes_normalized',
        count(*),
        'Orders with whitespace or casing grime in promo_code'
    from orders
    where had_promo_code_grime

    union all

    select
        'payment_retry_attempts',
        count(*),
        'Payment rows with attempt_number > 1'
    from payments
    where attempt_number > 1

    union all

    select
        'orders_without_contract_match',
        count(*),
        'Orders missing an effective commission contract on placed_date'
    from fct_orders
    where contract_id is null

    union all

    select
        'assigned_orders_without_shift_match',
        count(*),
        'Courier-assigned orders falling outside any recorded courier shift'
    from fct_orders
    where courier_id is not null
      and not has_matched_shift

    union all

    select
        'order_total_math_mismatches',
        count(*),
        'Orders where total_amount != subtotal + delivery_fee - discount'
    from orders
    where total_amount != subtotal_amount + delivery_fee - discount_amount

)

select * from final
