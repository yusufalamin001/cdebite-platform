with source as (

    select * from {{ source('raw_data', 'driver_gps_pings') }}

),

renamed as (

    select
        trim(ping_id)                        as ping_id,
        trim(courier_id)                     as courier_id,
        nullif(trim(order_id), '')           as order_id,
        cast(ping_timestamp as timestamp)    as ping_timestamp_utc,
        cast(received_at as timestamp)       as received_at_utc,
        cast(latitude as decimal(9, 6))      as latitude,
        cast(longitude as decimal(9, 6))     as longitude,
        cast(speed_kmh as decimal(6, 2))     as speed_kmh,
        cast(heading_deg as decimal(6, 2))   as heading_deg,
        cast(accuracy_m as decimal(6, 2))    as accuracy_m,
        lower(trim(courier_status))          as courier_status,
        cast(battery_pct as integer)         as battery_pct,
        cast(_loaded_at as timestamp)        as _loaded_at_utc,
        _source
    from source

),

deduplicated as (

    select
        *,
        datediff(second, ping_timestamp_utc, received_at_utc) as receipt_lag_secs,
        row_number() over (
            partition by ping_id
            order by received_at_utc asc, _loaded_at_utc desc
        ) as rn
    from renamed

)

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
    _loaded_at_utc,
    _source
from deduplicated
where rn = 1
