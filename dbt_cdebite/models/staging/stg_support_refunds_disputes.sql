with source as (

    select * from {{ source('raw_data', 'support_refunds_disputes') }}

),

renamed as (

    select
        trim(ticket_id)                                                            as ticket_id,
        lower(regexp_replace(trim(order_id), '^#+', ''))                           as order_id,
        order_id                                                                   as raw_order_id,
        case
            when order_id != lower(regexp_replace(trim(order_id), '^#+', ''))
                then true
            else false
        end                                                                        as had_order_id_grime,
        lower(trim(reason))                                                        as refund_reason,
        cast(trim(refund_amount) as decimal(10, 2))                                as refund_amount,
        lower(trim(status))                                                        as refund_status,
        cast(to_timestamp(trim(created_at), 'YYYY-MM-DD HH24:MI') as timestamp)    as created_at_utc,
        cast(_loaded_at as timestamp)                                              as _loaded_at_utc,
        _source
    from source

)

select * from renamed
