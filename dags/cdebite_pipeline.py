from __future__ import annotations

import json
import logging
import os
import shlex
import urllib.request
from datetime import datetime, timedelta
from pathlib import Path

from airflow import DAG
from airflow.operators.bash import BashOperator

log = logging.getLogger(__name__)

PROJECT_ROOT = os.environ.get(
    "CDEBITE_PROJECT_ROOT",
    str(Path(__file__).resolve().parent.parent),
)
PYTHON_BIN = os.environ.get("CDEBITE_PYTHON", "python")
ALERT_WEBHOOK_URL = os.environ.get("ALERT_WEBHOOK_URL", "").strip()


def notify_failure(context: dict) -> None:
    """Log structured failure details and POST to an optional webhook URL."""
    ti = context.get("task_instance")
    dag_id = ti.dag_id if ti else "unknown_dag"
    task_id = ti.task_id if ti else "unknown_task"
    run_id = context.get("run_id", "unknown_run")
    log_url = ti.log_url if ti else ""
    exc = context.get("exception")

    message = (
        f"[CDEBite Airflow Failure] dag={dag_id} task={task_id} "
        f"run_id={run_id} error={exc} log={log_url}"
    )
    log.error(message)

    if not ALERT_WEBHOOK_URL:
        return

    payload = json.dumps({"text": message}).encode("utf-8")
    req = urllib.request.Request(
        ALERT_WEBHOOK_URL,
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            log.info("Failure alert webhook sent (status=%s).", resp.status)
    except Exception as webhook_err:  # never mask the underlying task error
        log.warning("Failed to send alert webhook: %s", webhook_err)


def _repo_cmd(command: str) -> str:
    q_root = shlex.quote(PROJECT_ROOT)
    return f"cd {q_root} && PYTHONPATH={q_root} {command}"


default_args = {
    "owner": "cdebite-data-eng",
    "depends_on_past": False,
    "retries": 2,
    "retry_delay": timedelta(minutes=2),
    "retry_exponential_backoff": True,
    "max_retry_delay": timedelta(minutes=10),
    "execution_timeout": timedelta(minutes=20),
    "email_on_failure": False,
    "on_failure_callback": notify_failure,
}

with DAG(
    dag_id="cdebite_elt_pipeline",
    description="Extract S3/Postgres/Sheets -> S3 Parquet -> Redshift raw_data -> dbt run/test/docs",
    start_date=datetime(2026, 10, 1),
    schedule="@daily",
    catchup=False,
    max_active_runs=1,
    default_args=default_args,
    tags=["cdebite", "elt", "redshift", "dbt"],
) as dag:
    extract_s3 = BashOperator(
        task_id="extract_s3",
        bash_command=_repo_cmd(f"{shlex.quote(PYTHON_BIN)} -m extract.run --source s3"),
    )

    extract_postgres = BashOperator(
        task_id="extract_postgres",
        bash_command=_repo_cmd(
            f"{shlex.quote(PYTHON_BIN)} -m extract.run --source postgres --date {{{{ ds }}}}"
        ),
    )

    extract_sheets = BashOperator(
        task_id="extract_sheets",
        bash_command=_repo_cmd(
            f"{shlex.quote(PYTHON_BIN)} -m extract.run --source sheets --date {{{{ ds }}}}"
        ),
    )

    load_redshift = BashOperator(
        task_id="load_redshift",
        bash_command=_repo_cmd(
            f"{shlex.quote(PYTHON_BIN)} -m load.redshift --source all --date {{{{ ds }}}}"
        ),
    )

    dbt_run = BashOperator(
        task_id="dbt_run",
        bash_command=_repo_cmd(f"{shlex.quote(PYTHON_BIN)} scripts/run_dbt.py run"),
    )

    dbt_test = BashOperator(
        task_id="dbt_test",
        bash_command=_repo_cmd(f"{shlex.quote(PYTHON_BIN)} scripts/run_dbt.py test"),
    )

    dbt_docs_generate = BashOperator(
        task_id="dbt_docs_generate",
        bash_command=_repo_cmd(f"{shlex.quote(PYTHON_BIN)} scripts/run_dbt.py docs generate"),
    )

    [extract_s3, extract_postgres, extract_sheets] >> load_redshift >> dbt_run >> dbt_test >> dbt_docs_generate
