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

`data/processed/` holds small tidy CSV exports for the dashboard; those are committed.
