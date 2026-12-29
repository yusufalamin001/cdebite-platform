FROM apache/airflow:2.10.5-python3.12

USER root
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends ...
RUN apt-get update \
    && apt-get install -y --no-install-recommends gcc libpq-dev \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /opt/cdebite /opt/cdebite-venv /opt/cdebite/secrets \
    && chown -R airflow:root /opt/cdebite /opt/cdebite-venv

USER airflow
WORKDIR /opt/cdebite

COPY --chown=airflow:root requirements-extract.txt requirements-dbt.txt ./
RUN python -m venv /opt/cdebite-venv \
    && /opt/cdebite-venv/bin/pip install --no-cache-dir --upgrade pip \
    && /opt/cdebite-venv/bin/pip install --no-cache-dir \
        -r requirements-extract.txt \
        -r requirements-dbt.txt

COPY --chown=airflow:root config/ ./config/
COPY --chown=airflow:root extract/ ./extract/
COPY --chown=airflow:root load/ ./load/
COPY --chown=airflow:root dbt_cdebite/ ./dbt_cdebite/
COPY --chown=airflow:root scripts/ ./scripts/
COPY --chown=airflow:root dags/ ./dags/

ENV CDEBITE_PROJECT_ROOT=/opt/cdebite \
    CDEBITE_PYTHON=/opt/cdebite-venv/bin/python \
    AIRFLOW__CORE__DAGS_FOLDER=/opt/cdebite/dags \
    AIRFLOW__CORE__LOAD_EXAMPLES=False \
    AIRFLOW__CORE__DAGS_ARE_PAUSED_AT_CREATION=True
