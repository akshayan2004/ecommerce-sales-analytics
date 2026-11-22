-- 14_delivery_by_state.sql
-- Q5: Which states get the slowest deliveries?
--
-- Run:  docker compose exec db psql -U analyst -d olist -f /sql/14_delivery_by_state.sql
--
-- Rules (docs/business_rules.md): D1 delivered only, D2 window 2017-01 to 2018-08,
-- D6 state = the order's own customer_id row, D7 delivery days = delivered - purchase,
-- D8 late = delivered date > estimated date (by date), D9 skip orders with no delivery
-- date, D10/D11 one review per order for the score column. Median over mean (long tail).
--
-- Output: one row per customer state (27), slowest median first, plus a final
-- 'ALL' row for the whole country (ROLLUP). avg_score only counts orders with a review.
-- Check: 28 rows. ALL = 96,203 orders (96,211 - 8 with no delivery date), median 10.2
--        days, late 6.79%, avg 4.16. Slowest median AM 25.9 days; fastest SP 7.2 days
--        (40,399 orders). Highest late rate AL 21.46% (avg 3.83); RJ 12.14% late.
-- Note: small states (e.g. RR, AP, AC) have well under 100 orders; read them with care.

WITH filtered_orders AS (
    SELECT
        o.order_id,
        o.customer_id,
        o.order_purchase_timestamp,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date
    FROM raw.orders o
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-09-01'
      AND o.order_delivered_customer_date IS NOT NULL               -- D9
),

latest_review AS (
    -- Same rule as query 13: D11 first, then D10; review_id breaks ties.
    SELECT DISTINCT ON (r.order_id)
        r.order_id,
        r.review_score
    FROM raw.order_reviews r
    JOIN filtered_orders fo ON fo.order_id = r.order_id
    WHERE r.review_creation_date >= fo.order_purchase_timestamp     -- D11
    ORDER BY r.order_id, r.review_answer_timestamp DESC, r.review_id
),

order_delivery AS (
    SELECT
        c.customer_state,
        EXTRACT(EPOCH FROM fo.order_delivered_customer_date - fo.order_purchase_timestamp)
            / 86400 AS delivery_days,
        fo.order_delivered_customer_date::date
            > fo.order_estimated_delivery_date::date AS is_late,
        lr.review_score
    FROM filtered_orders fo
    JOIN raw.customers c ON c.customer_id = fo.customer_id          -- D6
    LEFT JOIN latest_review lr ON lr.order_id = fo.order_id         -- keep unreviewed orders
)

-- ROLLUP adds one extra group over all rows; its customer_state is NULL, labelled 'ALL'.
-- GROUPING() = 1 on that row, used to sort it last.
SELECT
    COALESCE(customer_state, 'ALL') AS customer_state,
    COUNT(*) AS orders,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days))::numeric, 1)
        AS median_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delivery_days))::numeric, 1)
        AS p90_days,
    ROUND(AVG(delivery_days), 1) AS avg_days,
    ROUND(AVG(CASE WHEN is_late THEN 1.0 ELSE 0 END) * 100, 2) AS late_pct,
    ROUND(AVG(review_score), 2) AS avg_score
FROM order_delivery
GROUP BY ROLLUP (customer_state)
ORDER BY GROUPING(customer_state), median_days DESC, customer_state;
