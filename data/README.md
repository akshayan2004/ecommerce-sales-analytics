# Data

**Source:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle)
**License:** CC BY-NC-SA 4.0
**Coverage:** ~100k orders placed 2016 to 2018 on the Olist marketplace, anonymized.

## Download

Raw files are not committed (`data/raw/` is git-ignored). Put the 9 CSVs directly in `data/raw/`.

**Option A, manual:** sign in to Kaggle, open the link above, click *Download*, unzip into `data/raw/`.

**Option B, Kaggle CLI:** create an API token (Kaggle > Settings > API > Create New Token),
save it as `%USERPROFILE%\.kaggle\kaggle.json`, then:

```bash
pip install kaggle
kaggle datasets download -d olistbr/brazilian-ecommerce -p data/raw --unzip
```

Check with `python -m src.check_setup`.

## Files

| File | One row per |
|---|---|
| `olist_orders_dataset.csv` | order (status + purchase/approval/delivery timestamps) |
| `olist_order_items_dataset.csv` | item within an order (price, freight, product, seller) |
| `olist_order_payments_dataset.csv` | payment within an order (an order can have several) |
| `olist_order_reviews_dataset.csv` | customer review of an order (score 1 to 5) |
| `olist_customers_dataset.csv` | `customer_id` (one per order!) with `customer_unique_id` for the real person |
| `olist_products_dataset.csv` | product (category, dimensions) |
| `olist_sellers_dataset.csv` | seller (location) |
| `olist_geolocation_dataset.csv` | zip prefix to lat/lng (many rows per prefix) |
| `product_category_name_translation.csv` | Portuguese to English category names |

## Processed exports (`data/processed/`, committed)

Tidy CSVs for the Power BI dashboard, built by `python -m src.export` (database must be
loaded). Every file follows `docs/business_rules.md`, and the script stops if any total
differs from the SQL files. Olist hashes are replaced with integer keys to keep files small.

| File | One row per | Columns |
|---|---|---|
| `fact_orders.csv` | in-scope order (96,211) | `order_key`, `customer_key`, `purchase_date`, `customer_state`, `items`, `revenue`, `freight`, `delivery_days`, `days_vs_estimate` (+ = late), `is_late` (0/1), `review_score`, `reviewed_before_delivery` (0/1). Delivery columns are blank for the 8 orders with no delivery date, review columns for the 646 with no review. |
| `fact_order_items.csv` | order and category (97,007) | `order_key`, `category`, `items`, `revenue` |
| `dim_customers.csv` | customer (93,104) | `customer_key`, `cohort_month`, `frequency`, `monetary`, `recency_days`, `r_score`, `m_score`, `is_repeat` (0/1), `segment` |
| `cohort_retention.csv` | cohort and month offset (207) | output of `sql/11_cohort_retention.sql` query 1 |
| `category_pareto.csv` | category (74) | output of `sql/12_category_pareto.sql` |

Relationships for Power BI: `fact_orders.customer_key` -> `dim_customers.customer_key`
(many to one), `fact_order_items.order_key` -> `fact_orders.order_key` (many to one).

These derived files fall under the same CC BY-NC-SA 4.0 license as the source data.
