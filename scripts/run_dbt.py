from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from extract.common import target_session  # noqa: E402


def main() -> int:
    secret_arn = os.environ.get("REDSHIFT_ADMIN_SECRET_ARN")
    host = os.environ.get("REDSHIFT_HOST")
    if not secret_arn or not host:
        raise RuntimeError("Set REDSHIFT_HOST and REDSHIFT_ADMIN_SECRET_ARN first.")

    sm = target_session().client("secretsmanager")
    creds = json.loads(sm.get_secret_value(SecretId=secret_arn)["SecretString"])

    env = os.environ.copy()
    env["REDSHIFT_HOST"] = host.split(":")[0]
    env["REDSHIFT_USER"] = creds["username"]
    env["REDSHIFT_PASSWORD"] = creds["password"]
    env["DBT_PROFILES_DIR"] = str(ROOT / "dbt_cdebite")

    dbt_sibling = Path(sys.executable).with_name("dbt")
    dbt_bin = str(dbt_sibling) if dbt_sibling.is_file() else "dbt"

    cmd = [dbt_bin, *(sys.argv[1:] or ["build"])]
    return subprocess.call(cmd, cwd=ROOT / "dbt_cdebite", env=env)


if __name__ == "__main__":
    raise SystemExit(main())
