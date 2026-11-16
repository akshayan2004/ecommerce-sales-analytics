"""Verify the environment: Python packages, database connection, raw data files.

Run from the project root:  python -m src.check_setup
"""
import sys

from sqlalchemy import text

from src.db import RAW_DIR, get_engine

EXPECTED_FILES = [
    "olist_customers_dataset.csv",
    "olist_geolocation_dataset.csv",
    "olist_order_items_dataset.csv",
    "olist_order_payments_dataset.csv",
    "olist_order_reviews_dataset.csv",
    "olist_orders_dataset.csv",
    "olist_products_dataset.csv",
    "olist_sellers_dataset.csv",
    "product_category_name_translation.csv",
]


def check_database() -> bool:
    try:
        with get_engine().connect() as conn:
            version = conn.execute(text("SELECT version()")).scalar()
        print(f"[ok]   database: {version.split(',')[0]}")
        return True
    except Exception as exc:  # noqa: BLE001 - report any connection problem
        print(f"[fail] database: {exc.__class__.__name__}: {exc}".splitlines()[0])
        print("       Is Docker running? Try: docker compose up -d")
        return False


def check_raw_files() -> bool:
    missing = [f for f in EXPECTED_FILES if not (RAW_DIR / f).exists()]
    if missing:
        print(f"[todo] raw data: {len(EXPECTED_FILES) - len(missing)}/{len(EXPECTED_FILES)} files in data/raw/")
        print("       See data/README.md for download steps. Missing:")
        for f in missing:
            print(f"         - {f}")
        return False
    print(f"[ok]   raw data: all {len(EXPECTED_FILES)} CSV files present")
    return True


if __name__ == "__main__":
    print(f"[ok]   python {sys.version.split()[0]}")
    db_ok = check_database()
    data_ok = check_raw_files()
    sys.exit(0 if (db_ok and data_ok) else 1)
