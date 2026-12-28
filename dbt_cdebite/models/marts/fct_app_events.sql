{{ config(
    materialized='incremental',
    unique_key='event_id',
    incremental_strategy='delete+insert'
) }}

with source_events as (

    select * from {{ ref('stg_app_events') }}
    {% if is_incremental() %}
    where event_timestamp_utc >= dateadd(
        day,
        -{{ var('incremental_lookback_days', 3) }},
        (
            select coalesce(max(event_timestamp_utc), cast('1900-01-01' as timestamp))
            from {{ this }}
        )
    )
    {% endif %}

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
        event_timestamp_lisbon,
        ingested_at_utc,
        ingestion_lag_mins,
        promo_code,
        device_platform,
        app_version,
        city,
        cart_value,
        item_count,
        _loaded_at_utc
    from source_events

)

select * from final
