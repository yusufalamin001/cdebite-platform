with users as (

    select * from {{ ref('stg_users') }}

),

final as (

    select
        user_id,
        full_name,
        email,
        phone_number,
        city,
        account_status,
        signup_at_utc,
        updated_at_utc
    from users

)

select * from final
