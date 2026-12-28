with source as (

    select * from {{ source('raw_data', 'order_items') }}

),

renamed as (

    select
        trim(order_item_id)              as order_item_id,
        trim(order_id)                   as order_id,
        trim(item_name)                  as item_name,
        trim(item_category)              as item_category,
        cast(quantity as integer)        as quantity,
        cast(unit_price as decimal(10, 2)) as unit_price,
        cast(line_total as decimal(10, 2)) as line_total,
        cast(created_at as timestamp)    as created_at_utc,
        cast(_loaded_at as timestamp)    as _loaded_at_utc,
        _source
    from source

)

select * from renamed
