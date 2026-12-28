with source as (

    select * from {{ source('raw_data', 'users') }}

),

renamed as (

    select
        trim(user_id)                as user_id,
        trim(full_name)              as full_name,
        lower(trim(email))           as email,
        trim(phone_number)           as phone_number,
        trim(city)                   as city,
        cast(signup_at as timestamp) as signup_at_utc,
        lower(trim(account_status))  as account_status,
        cast(updated_at as timestamp) as updated_at_utc,
        cast(_loaded_at as timestamp) as _loaded_at_utc,
        _source
    from source

)

select * from renamed
