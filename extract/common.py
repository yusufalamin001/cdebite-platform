from __future__ import annotations

import io
import os
from datetime import datetime, timezone

import boto3
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq

DEFAULT_REGION = "eu-central-1"

MONEY = pa.decimal128(10, 2)
COORD = pa.decimal128(9, 6)

COLUMN_TYPES = {
    **dict.fromkeys(["subtotal_amount", "delivery_fee", "discount_amount",
                     "total_amount", "amount", "unit_price", "line_total"], MONEY),
    **dict.fromkeys(["latitude", "longitude",
                     "delivery_latitude", "delivery_longitude"], COORD),
    **dict.fromkeys(["quantity", "attempt_number", "avg_prep_time_mins"], pa.int64()),
}


def enforce_types(table: pa.Table) -> pa.Table:
    """Cast known columns to fixed types so Parquet always matches the DDL."""
    for i, name in enumerate(table.column_names):
        if name in COLUMN_TYPES:
            table = table.set_column(i, name, table[name].cast(COLUMN_TYPES[name]))
    return table

def make_aws_session(
    prefix: str,
    default_profile: str,
    region: str = DEFAULT_REGION,
) -> boto3.Session:
    """Use env vars in Docker/Airflow/CI; fall back to local AWS CLI profiles."""
    key_id = os.getenv(f"{prefix}_AWS_ACCESS_KEY_ID")
    secret = os.getenv(f"{prefix}_AWS_SECRET_ACCESS_KEY")
    token = os.getenv(f"{prefix}_AWS_SESSION_TOKEN")
    resolved_region = os.getenv(f"{prefix}_AWS_REGION", region)

    if key_id and secret:
        return boto3.Session(
            aws_access_key_id=key_id,
            aws_secret_access_key=secret,
            aws_session_token=token,
            region_name=resolved_region,
        )

    profile = os.getenv(f"{prefix}_AWS_PROFILE", default_profile)
    return boto3.Session(profile_name=profile, region_name=resolved_region)


def source_session() -> boto3.Session:
    """source account session (read-only access to S3 and SSM)."""
    return make_aws_session("SOURCE", default_profile="source")


def target_session() -> boto3.Session:
    """destination account session (writes to the raw S3 bucket)."""
    return make_aws_session("TARGET", default_profile="personal")


def get_raw_bucket() -> str:
    bucket = os.getenv("RAW_BUCKET")
    if not bucket:
        raise RuntimeError("RAW_BUCKET environment variable is not set.")
    return bucket


def build_raw_key(
    source: str,
    entity: str,
    partition: str,
    filename: str = "data.parquet",
) -> str:
    """Build a uniform raw lake key: raw/{source}/{entity}/{partition}/{filename}."""
    parts = {
        "source": source.strip("/"),
        "entity": entity.strip("/"),
        "partition": partition.strip("/"),
        "filename": filename.strip("/"),
    }
    for name, value in parts.items():
        if not value:
            raise ValueError(f"{name} cannot be empty when building raw S3 key.")
    return f"raw/{parts['source']}/{parts['entity']}/{parts['partition']}/{parts['filename']}"


def _to_arrow_table(data: pd.DataFrame | pa.Table) -> pa.Table:
    if isinstance(data, pa.Table):
        return data
    if isinstance(data, pd.DataFrame):
        return pa.Table.from_pandas(data, preserve_index=False)
    raise TypeError(f"Expected pyarrow.Table or pandas.DataFrame, got {type(data).__name__}")


def add_load_metadata(
    table: pa.Table,
    source: str,
    loaded_at: datetime | None = None,
) -> pa.Table:
    """Append _loaded_at (UTC microsecond timestamp) and _source without altering raw columns."""
    ts = loaded_at or datetime.now(timezone.utc)
    n = table.num_rows

    meta_cols = (
        ("_loaded_at", pa.array([ts] * n, type=pa.timestamp("us", tz="UTC"))),
        ("_source", pa.array([source] * n, type=pa.string())),
    )
    for name, col in meta_cols:
        if name in table.column_names:
            table = table.remove_column(table.column_names.index(name))
        table = table.append_column(name, col)
    return table


def write_raw(
    data: pd.DataFrame | pa.Table,
    source: str,
    entity: str,
    partition: str,
    filename: str = "data.parquet",
    bucket: str | None = None,
    s3_client=None,
    loaded_at: datetime | None = None,
) -> str:
    """Add load metadata and upload one Snappy Parquet object to the raw bucket."""
    resolved_bucket = bucket or get_raw_bucket()
    client = s3_client or target_session().client("s3")
    key = build_raw_key(source, entity, partition, filename)
    table = add_load_metadata(_to_arrow_table(data), source=source, loaded_at=loaded_at)

    buf = io.BytesIO()
    pq.write_table(
        table,
        buf,
        compression="snappy",
        coerce_timestamps="us",
        allow_truncated_timestamps=True,
        use_dictionary=True,
    )
    buf.seek(0)

    client.put_object(
        Bucket=resolved_bucket,
        Key=key,
        Body=buf,
        ContentType="application/octet-stream",
    )
    return f"s3://{resolved_bucket}/{key}"