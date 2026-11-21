-- 11_cohort_retention.sql
-- Q2: Do customers come back? (monthly cohort retention)
--
-- Run:  docker compose exec db psql -U analyst -d olist -f /sql/11_cohort_retention.sql
--
-- Rules (docs/business_rules.md): D1 delivered only, D2 window 2017-01 to 2018-08,
-- D5 a customer is a customer_unique_id (NOT customer_id). Section 3 defines cohort and
-- retention.
--
-- Query 1 output: one row per (cohort_month, months_since_first) where at least one
-- customer ordered (207 rows, long format for the dashboard). cohort_month is the month
-- of the customer's first in-scope order; retention_pct = customers / cohort size * 100.
-- Check: 2017-01 cohort 718 customers, month 1: 2 (0.28%);
--        2017-11 cohort 7,061 customers, month 1: 40 (0.57%), month 2: 26 (0.37%).
--
-- Query 2 output: one row, how many customers ever placed 2+ in-scope orders.
-- Check: 2,789 of 93,104 customers (3.00%).

-- Query 1: monthly cohort retention

WITH filtered_orders AS (
    SELECT o.order_purchase_timestamp, o.customer_id
    FROM raw.orders o
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-09-01'
),

customer_orders AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', fo.order_purchase_timestamp) AS order_month
    FROM filtered_orders fo
    JOIN raw.customers c ON c.customer_id = fo.customer_id
),

first_month AS (
    SELECT
        customer_unique_id,
        MIN(order_month) AS cohort_month
    FROM customer_orders
    GROUP BY customer_unique_id
),

activity AS (
    SELECT DISTINCT
        co.customer_unique_id,
        fm.cohort_month,
        (EXTRACT(YEAR  FROM AGE(co.order_month, fm.cohort_month)) * 12 + EXTRACT(MONTH FROM AGE(co.order_month, fm.cohort_month)))::int AS months_since_first
    FROM customer_orders co
    JOIN first_month fm ON fm.customer_unique_id = co.customer_unique_id
),

counts AS (
    SELECT
        cohort_month,
        months_since_first,
        COUNT(*) AS customers
    FROM activity
    GROUP BY cohort_month, months_since_first
)

SELECT
    TO_CHAR(cohort_month, 'YYYY-MM') AS cohort_month,
    months_since_first,
    customers,
    ROUND(
        customers * 100.0
        / FIRST_VALUE(customers) OVER (PARTITION BY cohort_month ORDER BY months_since_first),
        2
    ) AS retention_pct
FROM counts
ORDER BY cohort_month, months_since_first;

-- Query 2: share of customers who ever came back (2+ in-scope orders)

WITH orders_per_customer AS (
    SELECT
        c.customer_unique_id,
        COUNT(*) AS orders
    FROM raw.orders o
    JOIN raw.customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-09-01'
    GROUP BY c.customer_unique_id
)

SELECT
    COUNT(*) FILTER (WHERE orders >= 2) AS repeat_customers,
    COUNT(*) AS customers,
    ROUND(COUNT(*) FILTER (WHERE orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_pct
FROM orders_per_customer;
