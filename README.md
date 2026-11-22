# E-Commerce Customer & Sales Analytics

An end-to-end analysis of ~100k orders from Olist, a Brazilian online marketplace:
PostgreSQL for the data, SQL and pandas for the analysis, and a Power BI dashboard plus a
one-page executive summary for the results.

**Headline:** revenue grew 2.4x year over year, but only 3% of customers ever ordered a
second time, and late deliveries were the main cause of bad reviews (62% of late orders got
1 or 2 stars, against 9% on time).

![Overview page of the dashboard](docs/dashboard_overview.png)

## Business questions

| # | Question | Answer |
|---|---|---|
| 1 | How is revenue trending, and is there seasonality? | Jan to Aug 2018 revenue was 2.4x the same months of 2017, then held at about R$ 0.9M a month. Black Friday (Nov 2017) was the peak month. |
| 2 | Do customers come back? | Rarely: 3.0% of customers ever ordered twice, and at most 2.3% of a cohort returned within 6 months. The big Black Friday cohort returned less than average. |
| 3 | Which product categories drive revenue? | 18 of 74 categories make 81% of revenue; the top 5 make 40%. |
| 4 | Do late deliveries lead to bad reviews? | Yes: 2.27 stars late vs 4.29 on time. Ratings drop right after the promised date, not with delivery time itself. |
| 5 | Which states get the slowest deliveries? | The North is slowest but rarely late. The Northeast is late most often (Alagoas 21.5%), and Rio de Janeiro has 23% of all late orders. |
| 6 | Who are the most valuable customers? | One-time big spenders: 30% of customers, 57% of revenue. |

The full write-up, with recommendations and KPI definitions, is in
[docs/summary.md](docs/summary.md).

## Dashboard

A 3-page Power BI report ([dashboard/olist_sales.pbix](dashboard/olist_sales.pbix)), built
on the CSV exports in `data/processed/` so it opens without the database.

| Customers | Delivery |
|---|---|
| ![Customers page](docs/dashboard_customers.png) | ![Delivery page](docs/dashboard_delivery.png) |

- **Overview:** KPIs, monthly revenue, top 10 categories, Year slicer.
- **Customers:** monthly cohort retention (months 1 to 6) and RFM segments, share of
  customers vs share of revenue.
- **Delivery:** average review by days early or late, and a by-state table sorted by late rate.

## What's in the repo

```
sql/          01 schema, 02 data quality checks (32 checks, scope decisions D1-D15),
              10-14 one query file per business question
src/          load.py (CSVs -> Postgres), export.py + rfm.py (dashboard CSVs), db.py
notebooks/    rfm_segmentation.ipynb (RFM scores and named segments)
data/         README.md (source, download), processed/ (dashboard CSVs)
dashboard/    Power BI report
docs/         summary.md, business_rules.md (KPI definitions), data_dictionary.md,
              data_quality_log.md, schema.md, dashboard screenshots
```

## How it was done

1. **Load:** the 9 Olist CSVs (1.55M rows) into PostgreSQL 16 in Docker, with primary and
   foreign keys, in about 20 seconds.
2. **Check and scope:** 32 data quality checks, then documented decisions: delivered orders
   only, 20 full months (Jan 2017 to Aug 2018), revenue = item prices, one review per order.
   In scope: 96,211 orders, 93,104 customers, R$ 13.18M.
3. **Analyze:** one SQL file per question, using CTEs, window functions (`LAG`, running
   `SUM() OVER`, `FIRST_VALUE`) and cohort logic. Each file lists the numbers it should
   produce as a self-check.
4. **Segment:** RFM scoring in pandas (recency and spend quintiles, plus a repeat flag
   because 97% of customers order once).
5. **Report:** CSV exports in a star schema, the Power BI dashboard, and the executive summary.

Data traps handled along the way:
- `customer_id` is one per order; the real person is `customer_unique_id`. Using the wrong
  one hides every repeat customer.
- Orders have many items and many payments, so joining both onto orders double-counts
  revenue. Revenue comes from items only.
- 2016 and the last months of 2018 are partial and would distort the trend, so they are
  out of scope.

## How to run

Requires Python 3.10+ and Docker Desktop (running).

```bash
python -m venv .venv
.venv/Scripts/pip install -r requirements.txt     # macOS/Linux: .venv/bin/pip
cp .env.example .env
docker compose up -d
# download the 9 CSVs into data/raw/ (see data/README.md)
.venv/Scripts/python -m src.check_setup
.venv/Scripts/python -m src.load          # rebuilds schema `raw` and loads all CSVs (~20 s)
.venv/Scripts/python -m src.export        # writes the dashboard CSVs to data/processed/ (~8 s)
```

Run a SQL file against the database:

```bash
docker compose exec db psql -U analyst -d olist -f /sql/13_delivery_reviews.sql
```

To view the dashboard only, open `dashboard/olist_sales.pbix` in Power BI Desktop (free,
Windows). It reads the committed CSVs in `data/processed/`; if it can't find them, point
the data source to your copy of that folder (Transform data > Data source settings).

`docker compose down` stops the database (data persists in a volume); `docker compose down -v`
wipes it.

## Data

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)
on Kaggle, licensed CC BY-NC-SA 4.0. Raw files are not committed; the derived CSVs in
`data/processed/` fall under the same license.
