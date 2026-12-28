from __future__ import annotations

import argparse


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="CDEBite raw layer extraction runner.")
    parser.add_argument(
        "--source",
        required=True,
        choices=["s3", "postgres", "sheets", "all"],
        help="Which source to extract.",
    )
    parser.add_argument(
        "--date",
        default=None,
        help="Logical date in YYYY-MM-DD (used as dt partition for Postgres/Sheets, filter for S3).",
    )
    parser.add_argument(
        "--table",
        action="append",
        dest="tables",
        help="Specific Postgres table to extract (repeatable).",
    )
    parser.add_argument(
        "--entity",
        action="append",
        dest="entities",
        help="Specific S3 entity prefix to extract (repeatable).",
    )
    parser.add_argument(
        "--list-tables",
        action="store_true",
        help="List Postgres public tables and exit without extracting.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()

    if args.source == "postgres":
        from extract.postgres import extract_postgres

        extract_postgres(
            run_date=args.date,
            tables=args.tables,
            list_only=args.list_tables,
        )
        return

    if args.source == "s3":
        from extract.s3_events import extract_s3_events

        extract_s3_events(run_date=args.date, entities=args.entities)
        return

    if args.source == "sheets":
        from extract.sheets import extract_sheets

        extract_sheets(run_date=args.date)
        return

    if args.source == "all":
        from extract.postgres import extract_postgres
        from extract.s3_events import extract_s3_events
        from extract.sheets import extract_sheets

        extract_postgres(run_date=args.date, tables=args.tables)
        extract_s3_events(run_date=args.date, entities=args.entities)
        extract_sheets(run_date=args.date)


if __name__ == "__main__":
    main()