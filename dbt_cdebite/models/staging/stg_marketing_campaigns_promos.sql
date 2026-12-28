with source as (

    select * from {{ source('raw_data', 'marketing_campaigns_promos') }}

),

renamed as (

    select
        trim(campaign_promo_id)                           as campaign_promo_id,
        trim(campaign_name)                               as campaign_name,
        upper(trim(promo_code))                           as promo_code,
        promo_code                                        as raw_promo_code,
        lower(trim(discount_type))                        as discount_type,
        cast(trim(discount_value) as decimal(10, 2))      as discount_value,
        cast(trim(min_order_subtotal) as decimal(10, 2))  as min_order_subtotal,
        to_date(trim(start_date), 'YYYY-MM-DD')           as start_date,
        to_date(trim(end_date), 'YYYY-MM-DD')             as end_date,
        case
            when upper(trim(target_city)) = 'ALL' then 'ALL'
            else trim(target_city)
        end                                               as target_city,
        cast(_loaded_at as timestamp)                     as _loaded_at_utc,
        _source
    from source

)

select * from renamed
