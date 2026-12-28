with source as (

    select * from {{ source('raw_data', 'courier_shifts_incentives') }}

),

renamed as (

    select
        trim(shift_id)                                                                   as shift_id,
        trim(courier_id)                                                                 as courier_id,
        trim(city)                                                                       as city,
        lower(trim(vehicle_type))                                                        as vehicle_type,
        cast(to_timestamp(trim(shift_start_ts), 'YYYY-MM-DD HH24:MI:SS') as timestamp)   as shift_start_utc,
        cast(to_timestamp(trim(shift_end_ts), 'YYYY-MM-DD HH24:MI:SS') as timestamp)     as shift_end_utc,
        cast(trim(base_hourly_rate) as decimal(10, 2))                                   as base_hourly_rate,
        cast(trim(peak_bonus_per_order) as decimal(10, 2))                               as peak_bonus_per_order,
        cast(_loaded_at as timestamp)                                                    as _loaded_at_utc,
        _source
    from source

),

final as (

    select
        shift_id,
        courier_id,
        city,
        vehicle_type,
        shift_start_utc,
        shift_end_utc,
        cast(datediff(minute, shift_start_utc, shift_end_utc) / 60.0 as decimal(6, 2)) as shift_duration_hours,
        base_hourly_rate,
        peak_bonus_per_order,
        _loaded_at_utc,
        _source
    from renamed

)

select * from final
