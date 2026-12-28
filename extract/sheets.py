from __future__ import annotations

import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path

import gspread
import pandas as pd

from extract.common import get_raw_bucket, target_session, write_raw

SCOPES = ["https://www.googleapis.com/auth/spreadsheets.readonly"]
DEFAULT_SA_FILE = "secrets/google-sa.json"
DEFAULT_CONFIG_FILE = "config/sheets.json"


def _authorize_gspread() -> gspread.Client:
    """Authenticate via inline env JSON (Docker/Airflow) or local key file (WSL)."""
    inline_creds = os.getenv("GOOGLE_SERVICE_ACCOUNT_JSON")
    if inline_creds:
        return gspread.service_account_from_dict(
            json.loads(inline_creds),
            scopes=SCOPES,
        )

    sa_path = Path(os.getenv("GOOGLE_SA_FILE", DEFAULT_SA_FILE))
    if not sa_path.is_file():
        raise FileNotFoundError(
            f"Service account key not found at {sa_path}. "
            "Set GOOGLE_SA_FILE or GOOGLE_SERVICE_ACCOUNT_JSON."
        )
    return gspread.service_account(filename=str(sa_path), scopes=SCOPES)


def _load_sheets_config() -> dict:
    """Load sheet entity-to-ID mapping from env JSON or config file."""
    inline_cfg = os.getenv("SHEETS_CONFIG_JSON")
    if inline_cfg:
        return json.loads(inline_cfg)

    cfg_path = Path(os.getenv("SHEETS_CONFIG_FILE", DEFAULT_CONFIG_FILE))
    if not cfg_path.is_file():
        raise FileNotFoundError(
            f"Sheets config not found at {cfg_path}. "
            "Create config/sheets.json or set SHEETS_CONFIG_JSON."
        )
    return json.loads(cfg_path.read_text(encoding="utf-8"))


def _slugify(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", name.strip().lower()).strip("_")


def _values_to_raw_df(values: list[list[str]], entity_label: str) -> pd.DataFrame:
    """Convert raw sheet rows into an all-string DataFrame without cleaning headers or cells."""
    headers = values[0]
    if any(h == "" for h in headers):
        raise ValueError(f"Blank column header found in '{entity_label}': {headers}")
    if len(headers) != len(set(headers)):
        raise ValueError(f"Duplicate column header found in '{entity_label}': {headers}")

    width = len(headers)
    rows: list[list[str]] = []
    for row in values[1:]:
        if not any(cell != "" for cell in row):
            continue
        padded = row + [""] * (width - len(row)) if len(row) < width else row[:width]
        rows.append(padded)

    return pd.DataFrame(rows, columns=headers, dtype=str)


def extract_sheets(run_date: str | None = None) -> list[str]:
    """Extract configured Google Sheets to s3://<raw>/raw/sheets/<entity>/dt=<date>/data.parquet."""
    effective_date = run_date or datetime.now(timezone.utc).strftime("%Y-%m-%d")
    datetime.strptime(effective_date, "%Y-%m-%d")
    partition = f"dt={effective_date}"
    loaded_at = datetime.now(timezone.utc)

    gc = _authorize_gspread()
    config = _load_sheets_config()
    bucket = get_raw_bucket()
    raw_s3 = target_session().client("s3")

    written: list[str] = []
    for entity_name, spec in config.items():
        if isinstance(spec, str):
            spreadsheet_id = spec
            target_tab = None
        elif isinstance(spec, dict):
            spreadsheet_id = spec["spreadsheet_id"]
            target_tab = spec.get("worksheet")
        else:
            raise ValueError(f"Invalid config for '{entity_name}': expected str or dict.")

        sh = gc.open_by_key(spreadsheet_id)
        if target_tab:
            worksheets = [sh.worksheet(target_tab)]
        else:
            worksheets = sh.worksheets()

        multi_tab = len(worksheets) > 1
        for ws in worksheets:
            values = ws.get_all_values(value_render_option="FORMATTED_VALUE")
            entity = f"{entity_name}__{_slugify(ws.title)}" if multi_tab else entity_name
            if not values:
                print(f"[sheets] WARNING: '{entity}' is empty, skipping.")
                continue

            df = _values_to_raw_df(values, entity_label=entity)
            uri = write_raw(
                df,
                source="sheets",
                entity=entity,
                partition=partition,
                filename="data.parquet",
                bucket=bucket,
                s3_client=raw_s3,
                loaded_at=loaded_at,
            )
            print(f"[sheets] {entity}: {len(df)} rows -> {uri}")
            written.append(uri)

    return written