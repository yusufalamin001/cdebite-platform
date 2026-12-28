with source as (

    select * from {{ source('raw_data', 'restaurant_commission_contracts') }}

),

renamed as (

    select
        trim(contract_id)                              as contract_id,
        trim(restaurant_id)                            as restaurant_id,
        trim(restaurant_name)                          as restaurant_name,
        cast(trim(commission_pct) as decimal(5, 2))    as commission_pct,
        cast(trim(onboarding_fee) as decimal(10, 2))   as onboarding_fee,
        to_date(trim(effective_from), 'YYYY-MM-DD')    as effective_from,
        to_date(trim(effective_to), 'YYYY-MM-DD')      as effective_to,
        cast(_loaded_at as timestamp)                  as _loaded_at_utc,
        _source
    from source

)

select * from renamed
