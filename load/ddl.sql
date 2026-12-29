CREATE SCHEMA IF NOT EXISTS raw_data;

CREATE TABLE IF NOT EXISTS raw_data.app_events (
    event_id VARCHAR(256),
    session_id VARCHAR(256),
    user_id VARCHAR(256),
    order_id VARCHAR(256),
    restaurant_id VARCHAR(256),
    event_name VARCHAR(256),
    event_timestamp TIMESTAMPTZ,
    ingested_at TIMESTAMPTZ,
    promo_code VARCHAR(256),
    device_platform VARCHAR(128),
    app_version VARCHAR(128),
    city VARCHAR(256),
    event_properties VARCHAR(MAX),
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.driver_gps_pings (
    ping_id VARCHAR(256),
    courier_id VARCHAR(256),
    order_id VARCHAR(256),
    ping_timestamp TIMESTAMPTZ,
    received_at TIMESTAMPTZ,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    speed_kmh DOUBLE PRECISION,
    heading_deg DOUBLE PRECISION,
    accuracy_m DOUBLE PRECISION,
    courier_status VARCHAR(128),
    battery_pct BIGINT,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.couriers (
    courier_id VARCHAR(256),
    full_name VARCHAR(512),
    phone_number VARCHAR(128),
    city VARCHAR(256),
    vehicle_type VARCHAR(128),
    created_at TIMESTAMPTZ,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.order_items (
    order_item_id VARCHAR(256),
    order_id VARCHAR(256),
    item_name VARCHAR(512),
    item_category VARCHAR(256),
    quantity BIGINT,
    unit_price NUMERIC(10, 2),
    line_total NUMERIC(10, 2),
    created_at TIMESTAMPTZ,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.orders (
    order_id VARCHAR(256),
    user_id VARCHAR(256),
    restaurant_id VARCHAR(256),
    delivery_latitude NUMERIC(9, 6),
    delivery_longitude NUMERIC(9, 6),
    courier_id VARCHAR(256),
    promo_code VARCHAR(256),
    order_status VARCHAR(128),
    subtotal_amount NUMERIC(10, 2),
    delivery_fee NUMERIC(10, 2),
    discount_amount NUMERIC(10, 2),
    total_amount NUMERIC(10, 2),
    placed_at TIMESTAMPTZ,
    preparing_at TIMESTAMPTZ,
    picked_up_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.payments (
    payment_id VARCHAR(256),
    order_id VARCHAR(256),
    payment_method VARCHAR(128),
    payment_status VARCHAR(128),
    amount NUMERIC(10, 2),
    currency VARCHAR(64),
    provider_txn_ref VARCHAR(256),
    attempt_number BIGINT,
    created_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.restaurants (
    restaurant_id VARCHAR(256),
    restaurant_name VARCHAR(512),
    cuisine_type VARCHAR(256),
    city VARCHAR(256),
    street_address VARCHAR(1024),
    latitude NUMERIC(9, 6),
    longitude NUMERIC(9, 6),
    avg_prep_time_mins BIGINT,
    is_active BOOLEAN,
    created_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.users (
    user_id VARCHAR(256),
    full_name VARCHAR(512),
    email VARCHAR(512),
    phone_number VARCHAR(128),
    city VARCHAR(256),
    signup_at TIMESTAMPTZ,
    account_status VARCHAR(128),
    updated_at TIMESTAMPTZ,
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.courier_shifts_incentives (
    shift_id VARCHAR(256),
    courier_id VARCHAR(256),
    city VARCHAR(256),
    vehicle_type VARCHAR(128),
    shift_start_ts VARCHAR(256),
    shift_end_ts VARCHAR(256),
    base_hourly_rate VARCHAR(128),
    peak_bonus_per_order VARCHAR(128),
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.marketing_campaigns_promos (
    campaign_promo_id VARCHAR(256),
    campaign_name VARCHAR(512),
    promo_code VARCHAR(256),
    discount_type VARCHAR(128),
    discount_value VARCHAR(128),
    min_order_subtotal VARCHAR(128),
    start_date VARCHAR(256),
    end_date VARCHAR(256),
    target_city VARCHAR(256),
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.restaurant_commission_contracts (
    contract_id VARCHAR(256),
    restaurant_id VARCHAR(256),
    restaurant_name VARCHAR(512),
    commission_pct VARCHAR(128),
    onboarding_fee VARCHAR(128),
    effective_from VARCHAR(256),
    effective_to VARCHAR(256),
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);

CREATE TABLE IF NOT EXISTS raw_data.support_refunds_disputes (
    ticket_id VARCHAR(256),
    order_id VARCHAR(256),
    reason VARCHAR(1024),
    refund_amount VARCHAR(128),
    status VARCHAR(128),
    created_at VARCHAR(256),
    _loaded_at TIMESTAMPTZ,
    _source VARCHAR(64)
);