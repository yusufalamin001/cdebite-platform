with restaurants as (

    select * from {{ ref('stg_restaurants') }}

),

final as (

    select
        restaurant_id,
        restaurant_name,
        cuisine_type,
        city,
        street_address,
        latitude,
        longitude,
        avg_prep_time_mins,
        is_active,
        created_at_utc,
        updated_at_utc
    from restaurants

)

select * from final
