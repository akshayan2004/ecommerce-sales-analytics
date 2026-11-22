"""Export tidy CSVs for the Power BI dashboard into data/processed/.

Run from the project root (database up and loaded):  python -m src.export

Star schema, all filtered by the business rules (docs/business_rules.md):
  fact_orders.csv        one row per in-scope order (D1, D2): money, delivery, review
  fact_order_items.csv   one row per (order, category): revenue by category (D13, D14)
  dim_customers.csv      one row per customer_unique_id (D5): cohort + RFM segment
  cohort_retention.csv   output of sql/11 query 1 (hard to rebuild in DAX)
  category_pareto.csv    output of sql/12 (ranked categories, cumulative share)

The 32-character Olist hashes are replaced with integer keys (order_key, customer_key)
to keep the files small; Power BI relates the tables on those keys.
"""
import re
import sys

import pandas as pd

from src.db import PROJECT_ROOT, PROCESSED_DIR, get_engine
from src.rfm import SEGMENT_ORDER, score_customers

IN_SCOPE = """
    SELECT o.*
    FROM raw.orders o
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-09-01'
"""

ORDERS_SQL = f"""
WITH filtered_orders AS ({IN_SCOPE}),

order_totals AS (
    -- Items only, never payments (D3). One row per order.
    SELECT oi.order_id,
           COUNT(*)              AS items,
           SUM(oi.price)         AS revenue,
           SUM(oi.freight_value) AS freight
    FROM raw.order_items oi
    JOIN filtered_orders fo ON fo.order_id = oi.order_id
    GROUP BY oi.order_id
),

latest_review AS (
    -- D11 (drop reviews created before purchase), then D10 (latest per order).
    SELECT DISTINCT ON (r.order_id)
        r.order_id, r.review_score, r.review_creation_date
    FROM raw.order_reviews r
    JOIN filtered_orders fo ON fo.order_id = r.order_id
    WHERE r.review_creation_date >= fo.order_purchase_timestamp
    ORDER BY r.order_id, r.review_answer_timestamp DESC, r.review_id
)

SELECT
    fo.order_id,
    c.customer_unique_id,
    fo.order_purchase_timestamp AS purchase_ts,
    c.customer_state,                                           -- D6
    ot.items,
    ot.revenue,
    ot.freight,
    ROUND((EXTRACT(EPOCH FROM fo.order_delivered_customer_date
                              - fo.order_purchase_timestamp) / 86400)::numeric, 2)
        AS delivery_days,                                       -- D7, NULL for D9
    fo.order_delivered_customer_date::date
        - fo.order_estimated_delivery_date::date AS days_vs_estimate,
    lr.review_score,
    lr.review_creation_date < fo.order_delivered_customer_date::date
        AS reviewed_before_delivery
FROM filtered_orders fo
JOIN raw.customers c ON c.customer_id = fo.customer_id
JOIN order_totals ot ON ot.order_id = fo.order_id
LEFT JOIN latest_review lr ON lr.order_id = fo.order_id
"""

ITEMS_SQL = f"""
WITH filtered_orders AS ({IN_SCOPE})
SELECT
    oi.order_id,
    CASE
        WHEN p.product_category_name = 'portateis_cozinha_e_preparadores_de_alimentos'
            THEN 'small_appliances_kitchen_food_prep'
        WHEN p.product_category_name = 'pc_gamer' THEN 'pc_gamer'
        WHEN p.product_category_name IS NULL THEN 'unknown'
        ELSE ct.product_category_name_english
    END AS category,
    COUNT(*)      AS items,
    SUM(oi.price) AS revenue
FROM filtered_orders fo
JOIN raw.order_items oi ON oi.order_id = fo.order_id
JOIN raw.products p ON p.product_id = oi.product_id
LEFT JOIN raw.category_translation ct ON ct.product_category_name = p.product_category_name
GROUP BY oi.order_id, 2
"""

# Expected values, from the SQL files and the RFM notebook.
EXPECTED_ORDERS = 96_211
EXPECTED_CUSTOMERS = 93_104
EXPECTED_REVENUE = 13_181_027.13
EXPECTED_SEGMENTS = {
    "Champions": 1_197, "Loyal, lapsing": 1_592, "Promising big spenders": 14_405,
    "New low spenders": 21_717, "At-risk big spenders": 13_778, "Hibernating": 22_326,
    "Lost": 18_089,
}


def sql_file_query(name: str, index: int = 0) -> str:
    """Return statement `index` of sql/<name>, with comments removed."""
    text = (PROJECT_ROOT / "sql" / name).read_text(encoding="utf-8")
    text = re.sub(r"--[^\n]*", "", text)              # comments may contain ';'
    statements = [s.strip() for s in text.split(";") if s.strip()]
    return statements[index]


def check(condition: bool, message: str) -> None:
    if not condition:
        sys.exit(f"[fail] {message}")


def main() -> None:
    engine = get_engine()
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)

    orders = pd.read_sql(ORDERS_SQL, engine, parse_dates=["purchase_ts"])
    orders["purchase_date"] = orders["purchase_ts"].dt.normalize()
    items = pd.read_sql(ITEMS_SQL, engine)
    cohorts = pd.read_sql(sql_file_query("11_cohort_retention.sql", 0), engine)
    pareto = pd.read_sql(sql_file_query("12_category_pareto.sql", 0), engine)

    check(len(orders) == EXPECTED_ORDERS, f"orders: {len(orders)} rows")
    check(round(orders["revenue"].sum(), 2) == EXPECTED_REVENUE, "orders: revenue total")
    check(round(items["revenue"].sum(), 2) == EXPECTED_REVENUE, "items: revenue total")
    check(len(cohorts) == 207, f"cohort_retention: {len(cohorts)} rows")
    check(len(pareto) == 74, f"category_pareto: {len(pareto)} rows")

    # Integer surrogate keys (sorted, so the same data always gets the same keys).
    order_key = {oid: i for i, oid in enumerate(sorted(orders["order_id"]), start=1)}
    customer_key = {cid: i for i, cid in
                    enumerate(sorted(orders["customer_unique_id"].unique()), start=1)}
    orders["order_key"] = orders["order_id"].map(order_key)
    orders["customer_key"] = orders["customer_unique_id"].map(customer_key)
    items["order_key"] = items["order_id"].map(order_key)
    check(items["order_key"].notna().all(), "items: every item matches an order")

    # Customers: cohort + RFM, from the same order rows.
    customers = (orders.groupby("customer_unique_id")
                 .agg(first_order=("purchase_ts", "min"),
                      last_order=("purchase_ts", "max"),   # timestamp, as in the notebook
                      frequency=("order_id", "size"),
                      monetary=("revenue", "sum"))
                 .reset_index())
    customers = score_customers(customers)
    customers["customer_key"] = customers["customer_unique_id"].map(customer_key)
    customers["cohort_month"] = customers["first_order"].dt.to_period("M").dt.to_timestamp()

    check(len(customers) == EXPECTED_CUSTOMERS, f"customers: {len(customers)} rows")
    sizes = customers["segment"].value_counts().to_dict()
    check(sizes == EXPECTED_SEGMENTS, f"segment sizes differ from the notebook: {sizes}")

    # Tidy column types for Power BI: 0/1 flags, blanks stay blank.
    orders["is_late"] = (orders["days_vs_estimate"] > 0).astype("Int64")
    orders.loc[orders["days_vs_estimate"].isna(), "is_late"] = pd.NA
    orders["reviewed_before_delivery"] = orders["reviewed_before_delivery"].astype("boolean").astype("Int64")
    orders["days_vs_estimate"] = orders["days_vs_estimate"].astype("Int64")
    orders["review_score"] = orders["review_score"].astype("Int64")
    customers["is_repeat"] = customers["is_repeat"].astype(int)
    customers["monetary"] = customers["monetary"].round(2)          # float sum noise
    cohorts["cohort_month"] = pd.to_datetime(cohorts["cohort_month"])  # '2017-01' -> date

    outputs = {
        "fact_orders.csv": orders[[
            "order_key", "customer_key", "purchase_date", "customer_state", "items",
            "revenue", "freight", "delivery_days", "days_vs_estimate", "is_late",
            "review_score", "reviewed_before_delivery"]].sort_values("order_key"),
        "fact_order_items.csv": items[["order_key", "category", "items", "revenue"]]
                                .sort_values(["order_key", "category"]),
        "dim_customers.csv": customers[[
            "customer_key", "cohort_month", "frequency", "monetary", "recency_days",
            "r_score", "m_score", "is_repeat", "segment"]].sort_values("customer_key"),
        "cohort_retention.csv": cohorts,
        "category_pareto.csv": pareto,
    }
    for name, df in outputs.items():
        path = PROCESSED_DIR / name
        df.to_csv(path, index=False, date_format="%Y-%m-%d")
        print(f"[ok]   {name:24} {len(df):>7,} rows  {path.stat().st_size / 1e6:5.1f} MB")

    print(f"[ok]   segments in order: {', '.join(SEGMENT_ORDER)}")


if __name__ == "__main__":
    main()
