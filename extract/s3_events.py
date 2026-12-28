from __future__ import annotations

import io
import os
from collections import defaultdict
from datetime import datetime, timezone

import pyarrow.parquet as pq

from extract.common import get_raw_bucket, source_session, target_session, write_raw

SOURCE_BUCKET = os.getenv("SOURCE_S3_BUCKET", "cde-capstone-project")
SOURCE_PREFIX = os.getenv("SOURCE_S3_PREFIX", "cdebite/")


def _iter_parquet_keys(s3_client, bucket: str, prefix: str):
    """Paginate through all .parquet keys under prefix."""
    paginator = s3_client.get_paginator("list_objects_v2")
    for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
        for obj in page.get("Contents", []):
            key = obj["Key"]
            if key.lower().endswith(".parquet"):
                yield key


def _parse_source_key(key: str, base_prefix: str) -> tuple[str, str, str]:
    """Split cdebite/<entity>/<partition...>/<filename> into its parts."""
    normalized_prefix = base_prefix.rstrip("/") + "/"
    rel = key[len(normalized_prefix):] if key.startswith(normalized_prefix) else key
    parts = [p for p in rel.split("/") if p]
    if len(parts) < 3:
        raise ValueError(f"Unexpected S3 key layout (expected entity/partition/file): {key}")
    entity = parts[0]
    partition = "/".join(parts[1:-1])
    filename = parts[-1]
    return entity, partition, filename


def extract_s3_events(
    run_date: str | None = None,
    entities: list[str] | None = None,
) -> list[str]:
    """Read raw Parquet files from source S3, attach load metadata, write to raw bucket."""
    date_segment = None
    if run_date:
        dt = datetime.strptime(run_date, "%Y-%m-%d")
        date_segment = f"year={dt.year:04d}/month={dt.month:02d}/day={dt.day:02d}"

    entity_filter = set(entities) if entities else None
    src_s3 = source_session().client("s3")
    raw_s3 = target_session().client("s3")
    bucket = get_raw_bucket()
    loaded_at = datetime.now(timezone.utc)

    written: list[str] = []
    file_counts: dict[str, int] = defaultdict(int)
    row_counts: dict[str, int] = defaultdict(int)

    for key in _iter_parquet_keys(src_s3, SOURCE_BUCKET, SOURCE_PREFIX):
        entity, partition, filename = _parse_source_key(key, SOURCE_PREFIX)
        if entity_filter and entity not in entity_filter:
            continue
        if date_segment and date_segment not in partition:
            continue

        obj = src_s3.get_object(Bucket=SOURCE_BUCKET, Key=key)
        buf = io.BytesIO(obj["Body"].read())
        table = pq.read_table(buf)

        uri = write_raw(
            table,
            source="s3",
            entity=entity,
            partition=partition,
            filename=filename,
            bucket=bucket,
            s3_client=raw_s3,
            loaded_at=loaded_at,
        )
        written.append(uri)
        file_counts[entity] += 1
        row_counts[entity] += table.num_rows

    for entity in sorted(file_counts):
        print(
            f"[s3] {entity}: {file_counts[entity]} file(s), "
            f"{row_counts[entity]} rows -> s3://{bucket}/raw/s3/{entity}/"
        )
    if not written:
        print(f"[s3] Warning: 0 files matched (date={run_date}, entities={entities})")

    return written