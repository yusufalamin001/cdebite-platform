with source as (

    select * from {{ source('raw_data', 'payments') }}

),

renamed as (

    select
        trim(payment_id)                  as payment_id,
        trim(order_id)                    as order_id,
        lower(trim(payment_method))       as payment_method,
        lower(trim(payment_status))       as payment_status,
        cast(amount as decimal(10, 2))    as amount,
        upper(trim(currency))             as currency,
        trim(provider_txn_ref)            as provider_txn_ref,
        cast(attempt_number as integer)   as attempt_number,
        cast(created_at as timestamp)     as created_at_utc,
        cast(updated_at as timestamp)     as updated_at_utc,
        cast(_loaded_at as timestamp)     as _loaded_at_utc,
        _source
    from source

)

select * from renamed
