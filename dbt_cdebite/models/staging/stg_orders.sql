with source as (

    select * from {{ source('raw_data', 'orders') }}

),

renamed as (

    select
        trim(order_id)                                     as order_id,
        trim(user_id)                                      as user_id,
        trim(restaurant_id)                                as restaurant_id,
        nullif(trim(courier_id), '')                       as courier_id,
        cast(delivery_latitude as decimal(9, 6))           as delivery_latitude,
        cast(delivery_longitude as decimal(9, 6))          as delivery_longitude,
        nullif(upper(trim(promo_code)), '')                as promo_code,
        promo_code                                         as raw_promo_code,
        case
            when promo_code is not null
             and promo_code != upper(trim(promo_code))
                then true
            else false
        end                                                as had_promo_code_grime,
        lower(trim(order_status))                          as order_status,
        cast(subtotal_amount as decimal(10, 2))            as subtotal_amount,
        cast(delivery_fee as decimal(10, 2))               as delivery_fee,
        cast(discount_amount as decimal(10, 2))            as discount_amount,
        cast(total_amount as decimal(10, 2))               as total_amount,
        cast(placed_at as timestamp)                       as placed_at_utc,
        cast(preparing_at as timestamp)                    as preparing_at_utc,
        cast(picked_up_at as timestamp)                    as picked_up_at_utc,
        cast(delivered_at as timestamp)                    as delivered_at_utc,
        cast(cancelled_at as timestamp)                    as cancelled_at_utc,
        cast(updated_at as timestamp)                      as updated_at_utc,
        cast(_loaded_at as timestamp)                      as _loaded_at_utc,
        _source
    from source

),

final as (

    select
        order_id,
        user_id,
        restaurant_id,
        courier_id,
        delivery_latitude,
        delivery_longitude,
        promo_code,
        raw_promo_code,
        had_promo_code_grime,
        order_status,
        subtotal_amount,
        delivery_fee,
        discount_amount,
        total_amount,
        placed_at_utc,
        preparing_at_utc,
        picked_up_at_utc,
        delivered_at_utc,
        cancelled_at_utc,
        updated_at_utc,
        convert_timezone('UTC', 'Europe/Lisbon', placed_at_utc) as placed_at_lisbon,
        _loaded_at_utc,
        _source
    from renamed

)

select * from final
