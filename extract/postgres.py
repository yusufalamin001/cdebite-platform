from __future__ import annotations

import json
import os
from datetime import datetime, timezone

import pyarrow as pa
import pandas as pd
import psycopg2
from psycopg2 import sql

from extract.common import enforce_types, get_raw_bucket, source_session, target_session, write_raw

DEFAULT_SSM_PARAM = "/production/supabase/database/credentials"
DEFAULT_PG_SCHEMA = "cde_capstone_project"
REQUIRED_CRED_KEYS = {"database_name", "host", "password", "username"}


def _get_pg_credentials(ssm_client) -> dict:
    """Fetch Supabase Postgres credentials into memory from SSM Parameter Store."""
    param_name = os.getenv("SUPABASE_SSM_PARAM", DEFAULT_SSM_PARAM)
    resp = ssm_client.get_parameter(Name=param_name, WithDecryption=True)
    creds = json.loads(resp["Parameter"]["Value"])
    missing = REQUIRED_CRED_KEYS - set(creds.keys())
    if missing:
        raise ValueError(f"SSM secret missing keys: {sorted(missing)}")
    return creds


def _connect(creds: dict):
    """Open a read connection to Supabase Postgres using SSL by default."""
    return psycopg2.connect(
        host=creds["host"],
        port=int(creds.get("port", 5432)),
        dbname=creds["database_name"],
        user=creds["username"],
        password=creds["password"],
        sslmode=os.getenv("PG_SSLMODE", "require"),
        connect_timeout=15,
    )


def list_tables(conn, schema: str) -> list[str]:
    """Return all base table names in the given schema."""
    query = """
        SELECT table_name
        FROM information_schema.tables
        WHERE table_schema = %s
          AND table_type = 'BASE TABLE'
        ORDER BY table_name
    """
    with conn.cursor() as cur:
        cur.execute(query, (schema,))
        return [row[0] for row in cur.fetchall()]


def extract_postgres(
    run_date: str | None = None,
    tables: list[str] | None = None,
    schema: str | None = None,
    list_only: bool = False,
) -> list[str]:
    """Extract raw Postgres tables to s3://<raw>/raw/postgres/<table>/dt=<date>/data.parquet."""
    resolved_schema = schema or os.getenv("PG_SCHEMA", DEFAULT_PG_SCHEMA)
    effective_date = run_date or datetime.now(timezone.utc).strftime("%Y-%m-%d")
    datetime.strptime(effective_date, "%Y-%m-%d")
    partition = f"dt={effective_date}"
    loaded_at = datetime.now(timezone.utc)

    ssm_client = source_session().client("ssm")
    creds = _get_pg_credentials(ssm_client)
    conn = _connect(creds)

    written: list[str] = []
    try:
        available = list_tables(conn, schema=resolved_schema)
        if list_only:
            print(f"Tables in schema '{resolved_schema}': {available}")
            return []

        if tables:
            unknown = [t for t in tables if t not in available]
            if unknown:
                raise ValueError(
                    f"Unknown table(s) {unknown}. Available in '{resolved_schema}': {available}"
                )
            selected = tables
        else:
            selected = available

        bucket = get_raw_bucket()
        raw_s3 = target_session().client("s3")

        for table in selected:
            with conn.cursor() as cur:
                stmt = sql.SQL("SELECT * FROM {}.{}").format(
                    sql.Identifier(resolved_schema),
                    sql.Identifier(table),
                )
                cur.execute(stmt)
                columns = [desc.name for desc in cur.description]
                rows = cur.fetchall()

            df = pd.DataFrame(rows, columns=columns)
            data = enforce_types(pa.Table.from_pandas(df, preserve_index=False))
            uri = write_raw(
                data,
                source="postgres",
                entity=table,
                partition=partition,
                filename="data.parquet",
                bucket=bucket,
                s3_client=raw_s3,
                loaded_at=loaded_at,
            )
            print(f"[postgres] {table}: {len(df)} rows -> {uri}")
            written.append(uri)
    finally:
        conn.close()

    return written