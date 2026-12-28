with couriers as (

    select * from {{ ref('stg_couriers') }}

),

final as (

    select
        courier_id,
        full_name,
        phone_number,
        city,
        vehicle_type,
        created_at_utc
    from couriers

)

select * from final
