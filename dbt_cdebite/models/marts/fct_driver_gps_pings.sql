{{ config(
    materialized='incremental',
    unique_key='ping_id',
    incremental_strategy='delete+insert'
) }}

with source_pings as (

    select * from {{ ref('stg_driver_gps_pings') }}
    {% if is_incremental() %}
    where ping_timestamp_utc >= dateadd(
        day,
        -{{ var('incremental_lookback_days', 3) }},
        (
            select coalesce(max(ping_timestamp_utc), cast('1900-01-01' as timestamp))
            from {{ this }}
        )
    )
    {% endif %}

),

final as (

    select
        ping_id,
        courier_id,
        order_id,
        ping_timestamp_utc,
        received_at_utc,
        receipt_lag_secs,
        latitude,
        longitude,
        speed_kmh,
        heading_deg,
        accuracy_m,
        courier_status,
        battery_pct,
        _loaded_at_utc
    from source_pings

)

select * from final
