with source as (

    select * from {{ source('raw_data', 'couriers') }}

),

renamed as (

    select
        trim(courier_id)              as courier_id,
        trim(full_name)               as full_name,
        trim(phone_number)            as phone_number,
        trim(city)                    as city,
        lower(trim(vehicle_type))     as vehicle_type,
        cast(created_at as timestamp) as created_at_utc,
        cast(_loaded_at as timestamp) as _loaded_at_utc,
        _source
    from source

)

select * from renamed
