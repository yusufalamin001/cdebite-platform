# CDEBite Data Platform

A containerised ELT platform for CDEBite, a food delivery company operating in Lisbon, Porto, Braga and Coimbra. It extracts operational data from Amazon S3, PostgreSQL (Supabase) and Google Sheets into an S3 raw data lake as Parquet, loads it into Amazon Redshift Serverless, transforms and tests it with dbt, and runs every day under Apache Airflow. Infrastructure is provisioned with Terraform, and the Airflow image is built and published by GitHub Actions.

**Results at a glance**

- Late deliveries in Porto run 4.87 percentage points above Lisbon. Transit time is nearly the same in every city, so the gap arises before pickup.
- Orders with a promo code earn about €8.45 to €9.41 each before courier cost, against €13.88 without one. Courier cost data is too incomplete to say whether any promotion loses money.
- Reconciliation across 15,500 orders found no delivered-order payment mismatches, unrefunded cancelled charges, double charges, orphan refunds, order-total mismatches or unmatched commission contracts.

The full findings are in [Business findings](#business-findings).

## Table of contents

1. [Architecture](#architecture)
2. [How data flows](#how-data-flows)
3. [Design decisions and trade-offs](#design-decisions-and-trade-offs)
4. [Data model and quality](#data-model-and-quality)
5. [Business findings](#business-findings)
6. [Infrastructure](#infrastructure)
7. [Repository structure](#repository-structure)
8. [Running the project](#running-the-project)
9. [CI/CD](#cicd)
10. [Known limitations and roadmap](#known-limitations-and-roadmap)

## Architecture

![CDEBite architecture](docs/architecture.png)

The editable source is [`docs/architecture.svg`](docs/architecture.svg). The numbered badges tie each Airflow task in the top band to the data it produces below: 1 is extraction into the raw lake, 2 is the `COPY` into Redshift, 3 is the dbt models, 4 is the dbt tests and 5 is the model docs. Grey cards are sources, green is S3, purple is Redshift, coral is dbt, and violet is infrastructure and delivery. Dashed arrows show what Terraform provisions.

## How data flows

1. **Extract.** Three Airflow tasks run in parallel, one per source. `extract_s3` reads the event files (`App_Events`, `Driver_gps_pings`) from the source bucket. `extract_postgres` reads the six Supabase tables using credentials fetched from AWS SSM. `extract_sheets` reads the four Google Sheets through a service account.
2. **Raw lake.** Each extractor writes Parquet to the raw S3 bucket through one shared writer, which adds `_loaded_at` and `_source` columns. Raw values are not cleaned at this stage, though Postgres money, coordinate and count columns are cast to fixed types so they match the warehouse tables. Cleaning happens later, in dbt.
3. **Load.** `load_redshift` creates the schema and tables if they do not exist, then runs `COPY` from S3 into the `raw_data` schema, using an IAM role attached to the Redshift namespace.
4. **Transform and test.** `dbt_run` builds the staging, intermediate and mart models. `dbt_test` runs the data tests. `dbt_docs_generate` publishes model documentation.
5. **Failure handling.** Every task retries twice with exponential backoff and has a 20 minute timeout. A failure after the retries triggers `on_failure_callback`, which posts to a Slack or Discord webhook.

| Task | Runs after | Partition behaviour |
| :--- | :--- | :--- |
| `extract_s3` | none | Scans all source partitions on every run, so late-arriving data is picked up |
| `extract_postgres` | none | Receives `--date {{ ds }}` and writes the matching `dt=` partition |
| `extract_sheets` | none | Receives `--date {{ ds }}` and writes the matching `dt=` partition |
| `load_redshift` | all three extract tasks | Receives `--date {{ ds }}` |
| `dbt_run` | `load_redshift` | Full model build |
| `dbt_test` | `dbt_run` | Runs all tests |
| `dbt_docs_generate` | `dbt_test` | Generates docs |

The DAG is `cdebite_elt_pipeline`, scheduled `@daily` with `max_active_runs=1` and `catchup=False`.

## Design decisions and trade-offs

### Ingestion: how we arrived at custom Python

Ingestion was the most contested decision. We evaluated several managed and library options before writing our own extractors. The table shows what each option offered and why it was not the final choice.

| Option | Why we considered it | Why we did not use it |
| :--- | :--- | :--- |
| **Airbyte Cloud** | Managed connectors, built-in incremental state, and an Airflow operator to trigger syncs | Creating the API application (the client ID and secret Airflow needs) failed on our account, so Airflow could not trigger syncs |
| **Airbyte, self-hosted (`abctl`)** | Same connectors and UI, and its credentials do not depend on the Cloud application | Airbyte alone wants about 8 GB of RAM. The development machine gave WSL 7.7 GiB, Windows was already close to full, and Airflow had to run on the same machine |
| **Class-hosted Airbyte instance** | Zero local resources | The instance was taken down before the project was finished |
| **Fivetran** | Fully managed, free trial available | It writes to S3 only as managed Iceberg tables through AWS Glue. Reading those from Redshift means external schemas and a cross-account IAM role, and `COPY` of plain Parquet would no longer apply. That is too many new moving parts for the time available |
| **dlt** | A Python library that handles incremental state and Parquet output, so it means less code than hand-written extractors | It brings its own conventions (load-ID file names, column renaming, nested-table handling) that have to be configured so the raw layer stays raw. Plain Python gave direct control over S3 keys with no new framework to learn |
| **Dagster** (as orchestrator) | Modern orchestration with a managed cloud option | The project brief requires Apache Airflow for orchestration |
| **Custom Python (chosen)** | `boto3`, `psycopg2`, `gspread`, `pandas` and `pyarrow` behind one shared writer | See below |

**What custom Python gave us:** S3 keys depend only on source, entity and partition, so a rerun overwrites the same object instead of duplicating it. There is no extra service to host, and the code matches what the brief asks for, which is an extraction layer we develop ourselves.

**What it cost us:** we own the incremental logic, retries and schema handling, and there is more code to maintain than with a managed connector. We limit that cost by keeping source definitions in `config/` and sending every extractor through one writer, so adding a table is a configuration change.

### Other decisions

| Area | Choice | Alternatives | Trade-off accepted |
| :--- | :--- | :--- | :--- |
| **Warehouse** | Redshift Serverless, base 4 RPU, max 8 RPU, weekly usage limit of 40 RPU-hours | Provisioned Redshift, Databricks | The workload is small and bursty, so serverless avoids node sizing and bills only while queries run. It stays in the same AWS account and Terraform code. The usage limit only logs a breach, so queries are never cut off, but spend is not capped. At steady, heavy load provisioned would be cheaper |
| **Raw layer** | Parquet in S3, stored as received, with `_loaded_at` and `_source` added | Cleaning during extraction | Raw data keeps its duplicates and inconsistent formatting, but every cleaning step is visible in dbt and can be rerun. The bucket holds personal data, so public access is blocked and access is limited to named roles |
| **Loading** | One `load_redshift` task running `COPY` through an IAM role | One load task per source | The three loads cannot run in parallel. In return, the idempotent DDL (`CREATE SCHEMA/TABLE IF NOT EXISTS`) never runs concurrently, which avoids Redshift catalog lock errors |
| **Orchestration** | Airflow 2.10.5 with `LocalExecutor` and a Postgres metadata database | CeleryExecutor, a managed Airflow service | It runs on one machine with no Redis or Celery workers, which fits the memory available. It does not scale horizontally. A production deployment would use a managed or Kubernetes-based Airflow |
| **Packaging** | One image: Airflow base plus an isolated virtualenv (`/opt/cdebite-venv`) for the pinned extraction and dbt dependencies | Install everything into Airflow's own environment | The image is larger, but the pinned packages cannot clash with Airflow's own dependencies. `scripts/run_dbt.py` finds the `dbt` binary beside the virtualenv's Python |
| **Network access** | Redshift is publicly accessible, but the security group allows port 5439 from one `/32` address only. The default VPC is used | Private subnets with VPN or peering, a custom VPC | Airflow runs on a laptop, so the warehouse has to be reachable from outside AWS. If the laptop's IP changes, connections time out until `allowed_ip_cidr` is updated and Terraform is reapplied. A production system would use private networking |
| **Terraform layout** | One environment (`production`), parameterised by variables. Remote state in a separate, manually created S3 bucket with versioning | Separate staging and production environments, modules | The code supports a second environment through a new `.tfvars` file and a different state key, but only one is deployed, so there is no pre-production stage. `environment` and `region` have no defaults, so a missing value fails at plan time instead of silently targeting the wrong place |
| **Region** | `eu-central-1`, matching the source data | Other regions | The AWS organisation's region guardrail (a service control policy) originally allowed only three other regions, so `eu-central-1` was added to its allow list in the management account |
| **Secrets** | Redshift admin password managed by Redshift in Secrets Manager. `.env` and `secrets/google-sa.json` are git-ignored and docker-ignored. The Google key is mounted read-only | Password in a variable | No password appears in code, variables or Terraform state, and Gitleaks scans the full git history in CI. Local runs still use static IAM user keys, which a production setup would replace with roles or SSO |
| **Encryption** | S3 default encryption (SSE-S3) | Explicit encryption resource or a KMS key | Data is encrypted at rest, but the setting is not managed in code and a change made by hand would not be detected |
| **Idempotency** | Partitions keyed by the Airflow logical date (`{{ ds }}`), one active run at a time | Timestamp-based keys | Reruns overwrite the same partition. `extract_s3` deliberately ignores the date to catch late data, and the incremental models filter on arrival time with a 3-day lookback |
| **Access control** | The Redshift role can read only the raw bucket: `s3:ListBucket` and `s3:GetBucketLocation` on the bucket, `s3:GetObject` on its objects | Broader S3 permissions | `UNLOAD` or any write back to S3 would need a new statement |

## Data model and quality

dbt builds three layers on top of the loaded `raw_data` schema: **staging** (12 views), **intermediate** (4 views) and **marts** (13 models: 4 dimension tables, 5 fact tables including 2 incremental models, and 4 business marts).

**Staging** cleans each source table. In this dataset it:

- normalised 1,489 promo codes (casing and whitespace)
- removed 832 duplicate GPS pings
- repaired 220 malformed order IDs across 662 support refund tickets
- tracked 1,827 payment retry attempts instead of counting them as separate payments

**Intermediate** joins payments, refunds, commission contract rates and courier shift costs onto orders (4 views) before the marts aggregate them.

**Marts** answer the four business questions:

| Mart | Question it answers |
| :--- | :--- |
| `mart_delivery_sla_summary` | Where, and at which stage, are deliveries late? |
| `mart_promo_performance` | How does margin compare across promotions? |
| `mart_funnel_conversion` | How do sessions turn into orders on each platform? |
| `mart_data_reconciliation` | Can the financial numbers be trusted? |

**Tests:** 80 of 80 dbt tests passed in the scheduled containerised run (alongside 29 of 29 models built; `dbt docs generate` compiles all 109 nodes). The reconciliation mart checks orders against payments, refunds, order-total arithmetic and commission contracts.

## Business findings

### Delivery SLA (`mart_delivery_sla_summary`)

A delivery counts as late when it takes more than 60 minutes from placement to delivery. Average transit time is almost identical in all four cities (25.0 to 25.2 minutes), so the difference arises before pickup. The preparing-to-pickup stage covers both cooking and waiting for a courier, and the data cannot separate them.

| City | Late rate | Avg. preparing-to-pickup | Avg. transit time |
| :--- | :---: | :---: | :---: |
| Porto | 17.76% | 19.0 min | 25.2 min |
| Coimbra | 16.01% | 17.4 min | 25.1 min |
| Braga | 15.94% | 17.5 min | 25.0 min |
| Lisbon | 12.89% | 16.3 min | 25.2 min |

Porto's late rate is 4.87 percentage points above Lisbon's, and its preparing-to-pickup time is 2.7 minutes longer.

### Promotion profitability (`mart_promo_performance`)

| Promo code | Orders | Margin before courier cost | Avg. per order |
| :--- | :---: | :---: | :---: |
| SAVE20 | 855 | €8,042.91 | €9.41 |
| WELCOME15 | 806 | €7,374.82 | €9.15 |
| LUNCH10 | 849 | €7,415.91 | €8.73 |
| WEEKEND5 | 878 | €7,458.34 | €8.49 |
| VIP25 | 895 | €7,565.91 | €8.45 |
| No promo | 11,217 | €155,695.65 | €13.88 |

Margin here is commission plus delivery fee, minus discounts and approved refunds. Courier cost is left out because only 2,355 of 11,402 delivered orders match a shift, and those carry an average of about €54 to €61 each, since a shift's whole base pay is split across the few orders matched to it. `net_contribution_margin` includes that partial cost, so it should not be used to rank promotions or to call one loss-making.

### Funnel conversion (`mart_funnel_conversion`)

| Platform | Sessions | App opens | Orders placed |
| :--- | :---: | :---: | :---: |
| Android | 5,240 | 5,236 | 5,240 |
| Web | 5,191 | 5,190 | 5,191 |
| iOS | 5,069 | 5,069 | 5,069 |
| **Total** | **15,500** | **15,495** | **15,500** |

Conversion is almost 100% in this dataset, so the funnel is more useful for exposing tracking gaps than for measuring drop-off. Four Android orders and one Web order have no matching `app_open` event.

### Data quality and reconciliation (`mart_data_reconciliation`)

- 15,500 orders reconciled with 0 orphan refunds, 0 order-total mismatches and 0 unmatched commission contracts.
- Payment checks: 0 delivered orders where settled payments differ from the order total, 0 cancelled orders with unrefunded charges and 0 orders with more than one successful payment.
- **Known gap:** 12,216 courier-assigned orders have no matching courier shift record. `estimated_courier_cost` is therefore a partial estimate and should not be read as total courier spend.

### Recommendations

1. **Investigate the preparing-to-pickup stage in Porto, then Coimbra and Braga.** Record when couriers arrive at the restaurant, so kitchen delay can be separated from courier delay before choosing a fix.
2. **Do not retire a promotion on current data.** Every promo earns less per order than no promo, but a controlled test is needed to show whether promos add orders that would not have happened otherwise.
3. **Close the courier shift coverage gap.** Fix the shift-to-order matching upstream, and until then label `estimated_courier_cost` as partial in reports.
4. **Fix data hygiene at the source.** Enforce consistent promo-code casing and valid order IDs, deduplicate GPS telemetry at ingestion, and find out why five orders have no `app_open` event.
5. **Add anomaly alerts once history builds up.** With several weeks of data in Redshift, alert on late-delivery rates, promo margins and unmatched shift counts.

## Infrastructure

Terraform provisions everything except the state bucket, which has to exist before Terraform can run and is created by hand (versioned, public access blocked, tagged `ManagedBy = manual`).

| Resource | Purpose |
| :--- | :--- |
| S3 raw bucket | Raw Parquet layer. Versioned, with all four public access blocks enabled |
| IAM role for Redshift | Trusted by Redshift and Redshift Serverless. Read-only access to the raw bucket |
| Redshift Serverless namespace and workgroup | Warehouse (database `cdebite`). Admin password managed in Secrets Manager |
| Security group | Port 5439, allowed only from `allowed_ip_cidr` |
| Usage limit | Weekly compute threshold that logs a breach without stopping the workgroup |

Every resource is tagged through the provider's `default_tags` with `Project`, `Environment`, `Owner` and `ManagedBy`, so costs can be grouped once the tags are activated in AWS Billing.

## Repository structure

```text
cdebite-platform/
├── .github/workflows/
│   ├── ci.yml                 # Ruff, Compose and Hadolint, Terraform fmt/validate, actionlint, Gitleaks
│   └── cd.yml                 # Build and push the Docker image on merge to main
├── config/                    # Source and Google Sheets configuration
├── dags/
│   └── cdebite_pipeline.py    # cdebite_elt_pipeline DAG
├── dbt_cdebite/               # dbt project: models, tests, profiles
├── docs/
│   ├── airflow-dag-success.png  # Scheduled Airflow run screenshot
│   ├── architecture.png         # Diagram used in this README
│   └── architecture.svg         # Editable source of the diagram
├── extract/                   # S3, Postgres and Google Sheets extractors
├── load/
│   └── redshift.py            # Idempotent DDL and S3 Parquet COPY loader
├── scripts/
│   └── run_dbt.py             # Secrets Manager credential wrapper, dbt binary resolver
├── terraform/                 # AWS infrastructure
├── Dockerfile                 # Airflow image with an isolated /opt/cdebite-venv
├── docker-compose.yml         # LocalExecutor stack: Postgres, init, webserver, scheduler
├── requirements-extract.txt   # Pinned extraction and load dependencies
├── requirements-dbt.txt       # Pinned dbt dependencies
└── .env.example               # Environment variable template (no secrets)
```

## Running the project

### 1. Provision the infrastructure

Create the Terraform state bucket by hand (versioning on, public access blocked), then from `terraform/`:

```bash
export AWS_PROFILE=personal
terraform init
terraform plan
terraform apply
```

Set `allowed_ip_cidr` to your public IP with `/32` (for example in a git-ignored `local.auto.tfvars`). Read the plan before every apply. The outputs feed the next step:

| Terraform output | `.env` variable |
| :--- | :--- |
| `raw_bucket_name` | `RAW_BUCKET` |
| `redshift_endpoint` | `REDSHIFT_HOST` |
| `redshift_admin_secret_arn` | `REDSHIFT_ADMIN_SECRET_ARN` |
| `redshift_role_arn` | `REDSHIFT_IAM_ROLE_ARN` |

### 2. Configure the environment

```bash
cp .env.example .env
```

Fill in `SOURCE_AWS_*` (course account, read access), `TARGET_AWS_*` (your account), the four values above, `AIRFLOW__CORE__FERNET_KEY`, `AIRFLOW__WEBSERVER__SECRET_KEY` and `AIRFLOW_ADMIN_PASSWORD`. Leave the `*_SESSION_TOKEN` variables commented out when using static IAM keys. Optionally set `ALERT_WEBHOOK_URL` to a Slack incoming webhook, or a Discord webhook ending in `/slack`.

### 3. Add the Google service account key

Place the key at `secrets/google-sa.json`. Airflow runs as UID 50000 and GID 0, so give group 0 read access:

```bash
sudo chgrp 0 secrets/google-sa.json && chmod 640 secrets/google-sa.json
```

### 4. Build and start the stack

```bash
docker build -t cdebite-platform:latest .
docker compose config --quiet
docker compose up -d
docker compose exec airflow-scheduler airflow dags list-import-errors
```

### 5. Run the pipeline

Open `http://localhost:8080`, sign in with the admin credentials from `.env`, unpause `cdebite_elt_pipeline` and trigger a run.

**Notes**

- After changing `.env`, recreate the containers. A plain restart does not reload `env_file` values: `docker compose up -d --no-deps --force-recreate airflow-webserver airflow-scheduler`.
- If connections to Redshift time out, check that your current public IP matches `allowed_ip_cidr`. Update it and run `terraform apply` again, because home and mobile IPs change.

## CI/CD

`ci.yml` runs on every pull request to `main` and every push to `main`. It uses read-only repository permissions (`contents: read`), and its five jobs run in parallel.

| Job | Tool | What it checks |
| :--- | :--- | :--- |
| `python` | Ruff | `ruff check --select E,F,B --ignore E501` on `extract`, `load`, `scripts` and `dags`. This catches syntax and style errors (E), undefined names and unused imports (F), and likely bugs (B). Line length is ignored |
| `docker` | Docker Compose, Hadolint | Validates `docker-compose.yml` with `docker compose config --quiet` against `.env.example`, then lints the `Dockerfile`. Hadolint fails the job on warnings |
| `terraform` | Terraform | `terraform fmt -check -recursive`, `terraform init -backend=false` and `terraform validate`. The backend is skipped, so the job needs no AWS credentials |
| `workflows` | actionlint | Lints the GitHub Actions workflow files. The binary is downloaded at a pinned version and verified against a SHA-256 checksum before it runs |
| `secrets` | Gitleaks | Scans the full git history (`fetch-depth: 0`) for committed secrets, so a key removed in a later commit is still found |

`cd.yml` runs on pushes and merges to `main` (and on manual dispatch). It builds the image with Buildx, using the GitHub Actions layer cache, and pushes `latest` and the commit SHA to Docker Hub.

Image: `alamin10/cdebite-platform`. Required repository secrets: `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`. Gitleaks uses the built-in `GITHUB_TOKEN`, so it needs no extra secret.

Terraform is applied by hand on purpose. A pipeline that changes the AWS account would need stored cloud credentials and an approval step, which was out of scope. CI therefore stops at formatting and validation.

## Known limitations and roadmap

**Current limitations**

- `estimated_courier_cost` is partial because 12,216 courier-assigned orders have no matching shift record.
- Only one environment is deployed, so there is no staging stage in front of production.
- `LocalExecutor` runs on one machine and does not scale horizontally.
- The warehouse is reachable from the internet, restricted to a single IP address.
- Local runs use long-lived IAM user keys.
- Postgres and Sheets extracts are current-state snapshots, so rerunning a past date writes today's data into that partition.
- CI does not yet run `dbt parse` or any tests, and the image is only built after merge (in `cd.yml`), not on pull requests.

**Roadmap**

- Move to the slim Airflow base image (`apache/airflow:slim-2.10.5-python3.12`), which cuts the compressed base from about 406 MB to about 225 MB.
- Remove `gcc` and `libpq-dev` once every pinned package installs from prebuilt wheels.
- Install dependencies with `uv` and BuildKit cache mounts for faster CI builds.
- Add `dbt parse` and `pytest` to `ci.yml`, and build the image on pull requests.
- Add anomaly alerts on late-delivery rate, promo margin and unmatched shift counts once enough history exists.
- Move Redshift to private networking and replace static keys with roles or SSO.

## Project status

The pipeline runs end to end unattended. The scheduled run `scheduled__2026-12-28T00:00:00+00:00` extracted and loaded 235,793 rows across all 12 tables in 10m 21s (`00:00:02`–`00:10:23 UTC`), built 29 of 29 dbt models, passed 80 of 80 dbt tests (109 compiled nodes in `dbt docs generate`), and completed all 7 tasks with Airflow running under Docker Compose at `http://localhost:8080`. The Airflow image builds cleanly and `docker compose config --quiet` passes. CI checks Python, the Compose file, the Dockerfile, Terraform formatting and validity, the workflow files and the git history for secrets on every pull request.

![Scheduled Airflow run](docs/airflow-dag-success.png)

*Unattended scheduled run `scheduled__2026-12-28T00:00:00+00:00` in Airflow 2.10.5 — all 7 tasks succeeded (`extract_sheets`, `extract_s3`, `extract_postgres`, `load_redshift`, `dbt_run`, `dbt_test`, `dbt_docs_generate`).*