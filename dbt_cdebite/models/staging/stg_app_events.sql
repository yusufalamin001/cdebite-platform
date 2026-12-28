with source as (

    select * from {{ source('raw_data', 'app_events') }}

),

renamed as (

    select
        trim(event_id)                                     as event_id,
        trim(session_id)                                   as session_id,
        nullif(trim(user_id), '')                          as user_id,
        nullif(trim(order_id), '')                         as order_id,
        nullif(trim(restaurant_id), '')                    as restaurant_id,
        lower(trim(event_name))                            as event_name,
        cast(event_timestamp as timestamp)                 as event_timestamp_utc,
        cast(ingested_at as timestamp)                     as ingested_at_utc,
        nullif(upper(trim(promo_code)), '')                as promo_code,
        lower(trim(device_platform))                       as device_platform,
        trim(app_version)                                  as app_version,
        trim(city)                                         as city,
        event_properties                                   as raw_event_properties,
        case
            when event_properties is not null
             and can_json_parse(event_properties)
                then cast(
                    cast(
                        nullif(json_extract_path_text(event_properties, 'cart_value', true), '')
                        as double precision
                    ) as decimal(10, 2)
                )
        end                                                as cart_value,
        case
            when event_properties is not null
             and can_json_parse(event_properties)
                then cast(
                    nullif(json_extract_path_text(event_properties, 'item_count', true), '')
                    as integer
                )
        end                                                as item_count,
        cast(_loaded_at as timestamp)                      as _loaded_at_utc,
        _source
    from source

),

final as (

    select
        event_id,
        session_id,
        user_id,
        order_id,
        restaurant_id,
        event_name,
        event_timestamp_utc,
        ingested_at_utc,
        datediff(minute, event_timestamp_utc, ingested_at_utc)         as ingestion_lag_mins,
        convert_timezone('UTC', 'Europe/Lisbon', event_timestamp_utc)  as event_timestamp_lisbon,
        promo_code,
        device_platform,
        app_version,
        city,
        raw_event_properties,
        cart_value,
        item_count,
        _loaded_at_utc,
        _source
    from renamed

)

select * from final
