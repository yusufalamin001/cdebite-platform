with source as (

    select * from {{ source('raw_data', 'restaurants') }}

),

renamed as (

    select
        trim(restaurant_id)                  as restaurant_id,
        trim(restaurant_name)                as restaurant_name,
        trim(cuisine_type)                   as cuisine_type,
        trim(city)                           as city,
        trim(street_address)                 as street_address,
        cast(latitude as decimal(9, 6))      as latitude,
        cast(longitude as decimal(9, 6))     as longitude,
        cast(avg_prep_time_mins as integer)  as avg_prep_time_mins,
        is_active,
        cast(created_at as timestamp)        as created_at_utc,
        cast(updated_at as timestamp)        as updated_at_utc,
        cast(_loaded_at as timestamp)        as _loaded_at_utc,
        _source
    from source

)

select * from renamed
