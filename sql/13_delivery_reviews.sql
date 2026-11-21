-- 13_delivery_reviews.sql
-- Q4: Do late deliveries lead to bad reviews, and how much worse?
--
-- Run:  docker compose exec db psql -U analyst -d olist -f /sql/13_delivery_reviews.sql
--
-- Rules (docs/business_rules.md): D1 delivered only, D2 window 2017-01 to 2018-08,
-- D8 late = delivered date > estimated date (by date), D9 skip orders with no delivery
-- date, D10 latest review per order, D11 drop reviews created before the purchase,
-- D12 keep reviews created before delivery. Bad review = score <= 2.
--
-- Population: in-scope orders with a delivery date and a review: 96,211 - 8 with no
-- delivery date - 646 with no review = 95,557 orders (no overlap between the two).
--
-- Query 1 output: one row per delivery status (on time / late).
-- Check: on time 89,179 orders, avg 4.29, 9.25% bad; late 6,378 (6.67%), avg 2.27,
--        62.42% bad. Late orders get a bad review almost 7x as often.
--
-- Query 2 output: one row per bucket of days delivered vs the estimated date (dose-response).
-- Check: 8 rows summing to 95,557. Early buckets stay at 4.2-4.3 stars; 1-3 days late
--        drops to 3.29 (32.14% bad); 8-14 days late bottoms out at 1.67 (80.15% bad).
--
-- Query 3 output: late orders only, split by whether the review was written before or
-- after the parcel arrived.
-- Check: before arrival 4,749 orders, avg 1.84, 75.22% bad; after arrival 1,629,
--        avg 3.53, 25.11% bad.

-- One row per order: delivery timing + the order's final review. A temp view so the three
-- queries share it; it disappears when the psql session ends.
CREATE TEMP VIEW order_review_delivery AS
WITH filtered_orders AS (
    SELECT
        o.order_id,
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
    -- D11 first (drop impossible reviews), then D10 (keep the latest per order).
    -- review_id breaks ties so the result is the same on every run.
    SELECT DISTINCT ON (r.order_id)
        r.order_id,
        r.review_score,
        r.review_creation_date
    FROM raw.order_reviews r
    JOIN filtered_orders fo ON fo.order_id = r.order_id
    WHERE r.review_creation_date >= fo.order_purchase_timestamp     -- D11
    ORDER BY r.order_id, r.review_answer_timestamp DESC, r.review_id
)

SELECT
    fo.order_id,
    -- date - date is an integer number of days; positive = late, 0 = arrived on the day
    fo.order_delivered_customer_date::date
        - fo.order_estimated_delivery_date::date AS days_vs_estimate,
    lr.review_score,
    lr.review_creation_date < fo.order_delivered_customer_date::date AS reviewed_before_delivery
FROM filtered_orders fo
JOIN latest_review lr ON lr.order_id = fo.order_id;   -- inner join: no review, no row


-- Query 1: on time vs late

SELECT
    CASE WHEN days_vs_estimate > 0 THEN 'late' ELSE 'on time' END AS delivery_status,
    COUNT(*) AS orders,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS orders_pct,
    ROUND(AVG(review_score), 2) AS avg_score,
    ROUND(AVG(CASE WHEN review_score <= 2 THEN 1.0 ELSE 0 END) * 100, 2) AS bad_review_pct,
    ROUND(AVG(CASE WHEN review_score = 5 THEN 1.0 ELSE 0 END) * 100, 2) AS five_star_pct
FROM order_review_delivery
GROUP BY delivery_status
ORDER BY delivery_status DESC;   -- 'on time' first


-- Query 2: days vs estimate buckets

WITH bucketed AS (
    SELECT
        review_score,
        CASE
            WHEN days_vs_estimate <= -15 THEN 1
            WHEN days_vs_estimate <=  -8 THEN 2
            WHEN days_vs_estimate <=  -1 THEN 3
            WHEN days_vs_estimate  =   0 THEN 4
            WHEN days_vs_estimate <=   3 THEN 5
            WHEN days_vs_estimate <=   7 THEN 6
            WHEN days_vs_estimate <=  14 THEN 7
            ELSE 8
        END AS bucket_order
    FROM order_review_delivery
)

SELECT
    bucket_order,
    CASE bucket_order
        WHEN 1 THEN '15+ days early'
        WHEN 2 THEN '8-14 days early'
        WHEN 3 THEN '1-7 days early'
        WHEN 4 THEN 'on the day'
        WHEN 5 THEN '1-3 days late'
        WHEN 6 THEN '4-7 days late'
        WHEN 7 THEN '8-14 days late'
        WHEN 8 THEN '15+ days late'
    END AS delivery_bucket,
    COUNT(*) AS orders,
    ROUND(AVG(review_score), 2) AS avg_score,
    ROUND(AVG(CASE WHEN review_score <= 2 THEN 1.0 ELSE 0 END) * 100, 2) AS bad_review_pct,
    ROUND(AVG(CASE WHEN review_score = 5 THEN 1.0 ELSE 0 END) * 100, 2) AS five_star_pct
FROM bucketed
GROUP BY bucket_order
ORDER BY bucket_order;


-- Query 3: late orders, reviewed before vs after arrival (D12)

SELECT
    CASE WHEN reviewed_before_delivery THEN 'before arrival' ELSE 'after arrival' END
        AS review_written,
    COUNT(*) AS orders,
    ROUND(AVG(review_score), 2) AS avg_score,
    ROUND(AVG(CASE WHEN review_score <= 2 THEN 1.0 ELSE 0 END) * 100, 2) AS bad_review_pct
FROM order_review_delivery
WHERE days_vs_estimate > 0
GROUP BY review_written
ORDER BY review_written DESC;   -- 'before arrival' first
