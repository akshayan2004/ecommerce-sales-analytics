-- 10_revenue_trend.sql
-- Q1: How is revenue trending month over month, and is there seasonality?
--
-- Run:  docker compose exec db psql -U analyst -d olist -f /sql/10_revenue_trend.sql
--
-- Rules (docs/business_rules.md): D1 delivered only, D2 window 2017-01 to 2018-08,
-- D3 revenue = SUM(order_items.price), D4 AOV = revenue / orders.
--
-- Output: one row per purchase month (20 rows), with orders, revenue, AOV, and revenue
-- change vs the previous month (MoM) and vs the same month a year earlier (YoY).
-- Check: SUM(orders) = 96,211 and SUM(revenue) = 13,181,027.13.

WITH filtered_orders AS (
    SELECT o.*
    FROM raw.orders o
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-09-01'
),

per_month AS (
    -- Joining items gives one row per item, so orders are counted with DISTINCT.
    SELECT
        DATE_TRUNC('month', fo.order_purchase_timestamp) AS order_month,
        COUNT(DISTINCT fo.order_id) AS total_orders,
        SUM(oi.price) AS revenue
    FROM filtered_orders fo
    JOIN raw.order_items oi ON oi.order_id = fo.order_id
    GROUP BY order_month
),

results (order_month, orders, revenue, aov, revenue_mom_pct, revenue_yoy_pct) AS (
    -- LAG(..., 12) means "12 rows back", which is 12 months back only because every
    -- month in the window has orders (20 rows for 20 months).
    SELECT
        order_month,
        total_orders,
        revenue,
        ROUND(revenue / total_orders, 2),
        ROUND((revenue - LAG(revenue, 1) OVER w) / NULLIF(LAG(revenue, 1) OVER w, 0) * 100, 2),
        ROUND((revenue - LAG(revenue, 12) OVER w) / NULLIF(LAG(revenue, 12) OVER w, 0) * 100, 2)
    FROM per_month
    WINDOW w AS (ORDER BY order_month)
)

SELECT TO_CHAR(order_month, 'YYYY-MM') AS month,
       orders,
       revenue,
       aov,
       revenue_mom_pct,
       revenue_yoy_pct
FROM results
ORDER BY order_month;
