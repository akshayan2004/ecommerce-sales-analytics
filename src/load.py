"""Load the 9 raw Olist CSVs into PostgreSQL (schema `raw`).

Run from the project root:  python -m src.load

Steps, all in ONE transaction (either everything loads or nothing changes):
  1. Run sql/01_schema.sql (drops and recreates schema `raw`).
  2. Bulk-load each CSV with PostgreSQL COPY, parents before children so the
     foreign keys can be checked as rows arrive.
  3. Verify row counts: every CSV record must be in the database.
"""
import csv
import sys
import time
from pathlib import Path

from src.db import PROJECT_ROOT, RAW_DIR, get_engine

SCHEMA_SQL = PROJECT_ROOT / "sql" / "01_schema.sql"

# (CSV file, target table). Order matters: referenced tables first.
TABLES = [
    ("product_category_name_translation.csv", "raw.category_translation"),
    ("olist_customers_dataset.csv", "raw.customers"),
    ("olist_sellers_dataset.csv", "raw.sellers"),
    ("olist_products_dataset.csv", "raw.products"),
    ("olist_geolocation_dataset.csv", "raw.geolocation"),
    ("olist_orders_dataset.csv", "raw.orders"),
    ("olist_order_items_dataset.csv", "raw.order_items"),
    ("olist_order_payments_dataset.csv", "raw.order_payments"),
    ("olist_order_reviews_dataset.csv", "raw.order_reviews"),
]

# Source columns renamed in the database (typos in the original dataset).
RENAMED_COLUMNS = {
    "product_name_lenght": "product_name_length",
    "product_description_lenght": "product_description_length",
}


def read_csv_info(path: Path) -> tuple[list[str], int]:
    """Return (header columns, number of data records) for a CSV file.

    Uses the csv module so quoted values spanning several lines (review comments)
    count as one record. utf-8-sig drops the byte-order mark some files start with.
    """
    with open(path, newline="", encoding="utf-8-sig") as f:
        reader = csv.reader(f)
        header = next(reader)
        records = sum(1 for _ in reader)
    return header, records


def copy_csv(cursor, path: Path, table: str, columns: list[str]) -> None:
    """Bulk-load one CSV with COPY. Empty unquoted fields become NULL."""
    column_list = ", ".join(RENAMED_COLUMNS.get(c, c) for c in columns)
    sql = (
        f"COPY {table} ({column_list}) FROM STDIN "
        "WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')"
    )
    with open(path, "rb") as f:
        cursor.copy_expert(sql, f)


def main() -> int:
    missing = [name for name, _ in TABLES if not (RAW_DIR / name).exists()]
    if missing:
        print(f"Missing files in data/raw/: {missing}. See data/README.md.")
        return 1

    conn = get_engine().raw_connection()
    results = []
    try:
        with conn.cursor() as cur:
            cur.execute(SCHEMA_SQL.read_text(encoding="utf-8"))
            for name, table in TABLES:
                path = RAW_DIR / name
                header, csv_rows = read_csv_info(path)
                start = time.perf_counter()
                copy_csv(cur, path, table, header)
                seconds = time.perf_counter() - start
                cur.execute(f"SELECT count(*) FROM {table}")
                db_rows = cur.fetchone()[0]
                results.append((table, csv_rows, db_rows, seconds))
            if any(csv_rows != db_rows for _, csv_rows, db_rows, _ in results):
                raise RuntimeError("row count mismatch between CSV and database")
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        _print_results(results)

    # Refresh planner statistics after a bulk load (must run outside a transaction).
    conn.autocommit = True
    with conn.cursor() as cur:
        cur.execute("ANALYZE")
    conn.close()
    print("\nLoaded and committed. Statistics refreshed (ANALYZE).")
    return 0


def _print_results(results) -> None:
    print(f"{'table':<26}{'csv rows':>12}{'db rows':>12}{'seconds':>9}  check")
    for table, csv_rows, db_rows, seconds in results:
        ok = "ok" if csv_rows == db_rows else "MISMATCH"
        print(f"{table:<26}{csv_rows:>12,}{db_rows:>12,}{seconds:>9.1f}  {ok}")


if __name__ == "__main__":
    sys.exit(main())
