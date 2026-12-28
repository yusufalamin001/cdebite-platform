from __future__ import annotations

import argparse
import json
import os
from datetime import datetime, timezone
from pathlib import Path

import psycopg2
from psycopg2 import sql

from extract.common import DEFAULT_REGION, get_raw_bucket, target_session

RAW_SCHEMA = "raw_data"
DDL_PATH = Path(__file__).with_name("ddl.sql")

DATASETS: dict[str, list[str]] = {
    "s3": [
        "app_events",
        "driver_gps_pings",
    ],
    "postgres": [
        "couriers",
        "order_items",
        "orders",
        "payments",
        "restaurants",
        "users",
    ],
    "sheets": [
        "courier_shifts_incentives",
        "marketing_campaigns_promos",
        "restaurant_commission_contracts",
        "support_refunds_disputes",
    ],
}


def _require_env(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f"{name} environment variable is not set.")
    return value


def _get_redshift_creds(secret_arn: str) -> dict:
    sm = target_session().client("secretsmanager")
    resp = sm.get_secret_value(SecretId=secret_arn)
    return json.loads(resp["SecretString"])


def _connect_redshift():
    host = _require_env("REDSHIFT_HOST").split(":")[0]
    port = int(os.getenv("REDSHIFT_PORT", "5439"))
    dbname = os.getenv("REDSHIFT_DB", "cdebite")
    secret_arn = _require_env("REDSHIFT_ADMIN_SECRET_ARN")
    creds = _get_redshift_creds(secret_arn)

    return psycopg2.connect(
        host=host,
        port=port,
        dbname=dbname,
        user=creds["username"],
        password=creds["password"],
        sslmode="require",
        connect_timeout=15,
    )


def _s3_uri(bucket: str, source: str, table: str, run_date: str) -> str:
    if source == "s3":
        return f"s3://{bucket}/raw/s3/{table}/"
    return f"s3://{bucket}/raw/{source}/{table}/dt={run_date}/"


def _apply_ddl(conn) -> None:
    ddl_sql = DDL_PATH.read_text(encoding="utf-8")
    statements = [stmt.strip() for stmt in ddl_sql.split(";") if stmt.strip()]
    with conn.cursor() as cur:
        for stmt in statements:
            cur.execute(stmt)
            conn.commit()
    total_tables = sum(len(tables) for tables in DATASETS.values())
    print(f"[load] Ensured {RAW_SCHEMA} schema and {total_tables} tables exist.")


def _print_last_load_errors(conn) -> None:
    try:
        conn.rollback()
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT file_name, column_name, column_type, error_message
                FROM sys_load_error_detail
                ORDER BY start_time DESC
                LIMIT 5
                """
            )
            rows = cur.fetchall()
        if rows:
            print("[load] Recent sys_load_error_detail rows:")
            for r in rows:
                print(" ", r)
    except Exception as err:
        print(f"[load] Could not fetch sys_load_error_detail: {err}")


def load_to_redshift(
    source: str = "all",
    run_date: str | None = None,
    ddl_only: bool = False,
) -> None:
    effective_date = run_date or datetime.now(timezone.utc).strftime("%Y-%m-%d")
    datetime.strptime(effective_date, "%Y-%m-%d")

    bucket = get_raw_bucket()
    iam_role_arn = _require_env("REDSHIFT_IAM_ROLE_ARN")
    region = os.getenv("TARGET_AWS_REGION", DEFAULT_REGION)

    sources = list(DATASETS.keys()) if source == "all" else [source]

    conn = _connect_redshift()
    try:
        _apply_ddl(conn)
        if ddl_only:
            return

        for src in sources:
            for table in DATASETS[src]:
                s3_path = _s3_uri(bucket, src, table, effective_date)
                try:
                    with conn.cursor() as cur:
                        cur.execute(
                            sql.SQL("DELETE FROM {}.{}").format(
                                sql.Identifier(RAW_SCHEMA),
                                sql.Identifier(table),
                            )
                        )
                        cur.execute(
                            sql.SQL(
                                "COPY {}.{} FROM {} IAM_ROLE {} REGION {} FORMAT AS PARQUET"
                            ).format(
                                sql.Identifier(RAW_SCHEMA),
                                sql.Identifier(table),
                                sql.Literal(s3_path),
                                sql.Literal(iam_role_arn),
                                sql.Literal(region),
                            )
                        )
                        cur.execute(
                            sql.SQL("SELECT COUNT(*) FROM {}.{}").format(
                                sql.Identifier(RAW_SCHEMA),
                                sql.Identifier(table),
                            )
                        )
                        count = cur.fetchone()[0]
                    conn.commit()
                    print(f"[load] {RAW_SCHEMA}.{table}: {count} rows <- {s3_path}")
                except Exception:
                    conn.rollback()
                    print(f"[load] FAILED on {RAW_SCHEMA}.{table} from {s3_path}")
                    _print_last_load_errors(conn)
                    raise
    finally:
        conn.close()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Load raw S3 Parquet into Redshift Serverless.")
    parser.add_argument(
        "--source",
        default="all",
        choices=["s3", "postgres", "sheets", "all"],
    )
    parser.add_argument(
        "--date",
        default=None,
        help="Logical date YYYY-MM-DD for postgres/sheets dt= partition.",
    )
    parser.add_argument(
        "--ddl-only",
        action="store_true",
        help="Create raw schema and tables only without running COPY.",
    )
    return parser.parse_args()


if __name__ == "__main__":
    args = parse_args()
    load_to_redshift(source=args.source, run_date=args.date, ddl_only=args.ddl_only)