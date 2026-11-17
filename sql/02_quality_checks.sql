-- 02_quality_checks.sql
-- Data quality checks on the raw Olist tables (schema `raw`, loaded by src/load.py).
-- Read-only: nothing is changed. Scope and cleaning decisions based on these results
-- are documented at the bottom of this file and applied in later SQL files.
--
-- Run:  docker compose exec db psql -U analyst -d olist -f /sql/02_quality_checks.sql
--
-- Part 1 returns one row per check:
--   bad_rows  rows (or orders, keys...) that fail the check
--   level     error = must be 0 for the analysis to be trusted
--             warn  = known issue, handled by a scope or cleaning rule
--             info  = worth knowing, no action needed
--   status    pass when bad_rows = 0, otherwise the level
--
-- Checks the schema already enforces are not repeated here: primary keys (no
-- duplicate orders, items, payments, customers, products, sellers), foreign keys (no
-- orphaned rows), NOT NULL columns and review_score between 1 and 5.

-- =====================================================================================
-- Part 1: checks
-- =====================================================================================
WITH
item_totals AS (
    SELECT order_id, SUM(price + freight_value) AS items_value
    FROM raw.order_items
    GROUP BY order_id
),
payment_totals AS (
    SELECT order_id, SUM(payment_value) AS paid_value
    FROM raw.order_payments
    GROUP BY order_id
),
delivered AS (
    SELECT * FROM raw.orders WHERE order_status = 'delivered'
),
checks (check_id, tbl, description, level, bad_rows) AS (

    -- ---- Orders: completeness ------------------------------------------------------
    SELECT 'O1', 'orders', 'orders with no items (any status)', 'warn',
           (SELECT COUNT(*) FROM raw.orders o
            WHERE NOT EXISTS (SELECT 1 FROM raw.order_items i WHERE i.order_id = o.order_id))
    UNION ALL
    SELECT 'O2', 'orders', 'DELIVERED orders with no items', 'error',
           (SELECT COUNT(*) FROM delivered o
            WHERE NOT EXISTS (SELECT 1 FROM raw.order_items i WHERE i.order_id = o.order_id))
    UNION ALL
    SELECT 'O3', 'orders', 'orders with no payment record', 'warn',
           (SELECT COUNT(*) FROM raw.orders o
            WHERE NOT EXISTS (SELECT 1 FROM raw.order_payments p WHERE p.order_id = o.order_id))
    UNION ALL
    SELECT 'O4', 'orders', 'delivered orders missing order_delivered_customer_date', 'warn',
           (SELECT COUNT(*) FROM delivered WHERE order_delivered_customer_date IS NULL)
    UNION ALL
    SELECT 'O5', 'orders', 'delivered orders missing order_approved_at', 'info',
           (SELECT COUNT(*) FROM delivered WHERE order_approved_at IS NULL)
    UNION ALL
    SELECT 'O6', 'orders', 'delivered orders missing order_delivered_carrier_date', 'info',
           (SELECT COUNT(*) FROM delivered WHERE order_delivered_carrier_date IS NULL)
    UNION ALL
    SELECT 'O7', 'orders', 'NOT delivered but has a customer delivery date', 'info',
           (SELECT COUNT(*) FROM raw.orders
            WHERE order_status <> 'delivered' AND order_delivered_customer_date IS NOT NULL)

    -- ---- Orders: timestamp order ---------------------------------------------------
    UNION ALL
    SELECT 'T1', 'orders', 'approved before purchase', 'error',
           (SELECT COUNT(*) FROM raw.orders WHERE order_approved_at < order_purchase_timestamp)
    UNION ALL
    SELECT 'T2', 'orders', 'delivered to customer before purchase', 'error',
           (SELECT COUNT(*) FROM raw.orders
            WHERE order_delivered_customer_date < order_purchase_timestamp)
    UNION ALL
    SELECT 'T3', 'orders', 'handed to carrier before purchase (up to 171 days early)', 'warn',
           (SELECT COUNT(*) FROM raw.orders
            WHERE order_delivered_carrier_date < order_purchase_timestamp)
    UNION ALL
    SELECT 'T4', 'orders', 'delivered to customer before handed to carrier', 'warn',
           (SELECT COUNT(*) FROM raw.orders
            WHERE order_delivered_customer_date < order_delivered_carrier_date)
    UNION ALL
    SELECT 'T5', 'orders', 'estimated delivery date before purchase', 'error',
           (SELECT COUNT(*) FROM raw.orders
            WHERE order_estimated_delivery_date < order_purchase_timestamp)

    -- ---- Money: items vs payments --------------------------------------------------
    UNION ALL
    SELECT 'M1', 'order_items', 'items with price <= 0', 'error',
           (SELECT COUNT(*) FROM raw.order_items WHERE price <= 0)
    UNION ALL
    SELECT 'M2', 'order_items', 'items with freight_value = 0 (free shipping)', 'info',
           (SELECT COUNT(*) FROM raw.order_items WHERE freight_value = 0)
    UNION ALL
    SELECT 'M3', 'order_items', 'items with freight_value < 0', 'error',
           (SELECT COUNT(*) FROM raw.order_items WHERE freight_value < 0)
    UNION ALL
    SELECT 'M4', 'orders', 'orders where payments and items (price + freight) differ by > R$1', 'warn',
           (SELECT COUNT(*) FROM item_totals i JOIN payment_totals p USING (order_id)
            WHERE ABS(i.items_value - p.paid_value) > 1)
    UNION ALL
    SELECT 'P1', 'order_payments', 'payment_type = not_defined', 'warn',
           (SELECT COUNT(*) FROM raw.order_payments WHERE payment_type = 'not_defined')
    UNION ALL
    SELECT 'P2', 'order_payments', 'payment_value = 0', 'info',
           (SELECT COUNT(*) FROM raw.order_payments WHERE payment_value = 0)
    UNION ALL
    SELECT 'P3', 'order_payments', 'payment_installments = 0 (should be >= 1)', 'info',
           (SELECT COUNT(*) FROM raw.order_payments WHERE payment_installments = 0)

    -- ---- Reviews -------------------------------------------------------------------
    UNION ALL
    SELECT 'R1', 'order_reviews', 'orders with more than one review', 'warn',
           (SELECT COUNT(*) FROM (SELECT order_id FROM raw.order_reviews
                                  GROUP BY order_id HAVING COUNT(*) > 1) x)
    UNION ALL
    SELECT 'R2', 'order_reviews', '...of which the scores disagree', 'warn',
           (SELECT COUNT(*) FROM (SELECT order_id FROM raw.order_reviews
                                  GROUP BY order_id HAVING COUNT(DISTINCT review_score) > 1) x)
    UNION ALL
    SELECT 'R3', 'order_reviews', 'review_id reused across several orders', 'info',
           (SELECT COUNT(*) FROM (SELECT review_id FROM raw.order_reviews
                                  GROUP BY review_id HAVING COUNT(DISTINCT order_id) > 1) x)
    UNION ALL
    SELECT 'R4', 'orders', 'delivered orders with no review', 'info',
           (SELECT COUNT(*) FROM delivered o
            WHERE NOT EXISTS (SELECT 1 FROM raw.order_reviews r WHERE r.order_id = o.order_id))
    UNION ALL
    SELECT 'R5', 'order_reviews', 'review created before the purchase', 'warn',
           (SELECT COUNT(*) FROM raw.order_reviews r JOIN raw.orders o USING (order_id)
            WHERE r.review_creation_date < o.order_purchase_timestamp)
    UNION ALL
    SELECT 'R6', 'order_reviews', 'review created before the order was delivered', 'info',
           (SELECT COUNT(*) FROM raw.order_reviews r JOIN delivered o USING (order_id)
            WHERE r.review_creation_date < o.order_delivered_customer_date::date)

    -- ---- Products and categories ---------------------------------------------------
    UNION ALL
    SELECT 'C1', 'products', 'products with no category', 'warn',
           (SELECT COUNT(*) FROM raw.products WHERE product_category_name IS NULL)
    UNION ALL
    SELECT 'C2', 'products', 'products whose category has no English translation', 'warn',
           (SELECT COUNT(*) FROM raw.products p
            WHERE p.product_category_name IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM raw.category_translation t
                              WHERE t.product_category_name = p.product_category_name))
    UNION ALL
    SELECT 'C3', 'products', 'products with missing or zero weight', 'info',
           (SELECT COUNT(*) FROM raw.products
            WHERE product_weight_g IS NULL OR product_weight_g = 0)

    -- ---- Customers and geolocation -------------------------------------------------
    UNION ALL
    SELECT 'G1', 'customers', 'people (customer_unique_id) seen in more than one state', 'info',
           (SELECT COUNT(*) FROM (SELECT customer_unique_id FROM raw.customers
                                  GROUP BY customer_unique_id
                                  HAVING COUNT(DISTINCT customer_state) > 1) x)
    UNION ALL
    SELECT 'G2', 'geolocation', 'exact duplicate rows', 'info',
           (SELECT COUNT(*) - COUNT(DISTINCT (geolocation_zip_code_prefix, geolocation_lat,
                                              geolocation_lng, geolocation_city,
                                              geolocation_state))
            FROM raw.geolocation)
    UNION ALL
    SELECT 'G3', 'geolocation', 'points outside Brazil''s bounding box', 'warn',
           (SELECT COUNT(*) FROM raw.geolocation
            WHERE geolocation_lat NOT BETWEEN -34 AND 6
               OR geolocation_lng NOT BETWEEN -74 AND -34)
    UNION ALL
    SELECT 'G4', 'customers', 'customer zip prefixes with no geolocation', 'info',
           (SELECT COUNT(DISTINCT c.customer_zip_code_prefix) FROM raw.customers c
            WHERE NOT EXISTS (SELECT 1 FROM raw.geolocation g
                              WHERE g.geolocation_zip_code_prefix = c.customer_zip_code_prefix))
)
SELECT check_id,
       tbl,
       description,
       bad_rows,
       CASE WHEN bad_rows = 0 THEN 'pass' ELSE level END AS status
FROM checks
ORDER BY check_id;

-- =====================================================================================
-- Part 2: time coverage (drives the analysis window)
-- Every calendar month in the data range, including months with zero orders.
-- =====================================================================================
WITH months AS (
    SELECT generate_series(
               DATE_TRUNC('month', MIN(order_purchase_timestamp)),
               DATE_TRUNC('month', MAX(order_purchase_timestamp)),
               INTERVAL '1 month') AS month
    FROM raw.orders
)
SELECT TO_CHAR(m.month, 'YYYY-MM') AS month,
       COUNT(o.order_id) AS orders,
       COUNT(o.order_id) FILTER (WHERE o.order_status = 'delivered') AS delivered,
       COUNT(o.order_id) FILTER (WHERE o.order_status IN ('canceled', 'unavailable')) AS canceled_or_unavailable
FROM months m
LEFT JOIN raw.orders o
       ON DATE_TRUNC('month', o.order_purchase_timestamp) = m.month
GROUP BY m.month
ORDER BY m.month;

-- =====================================================================================
-- Part 3: items vs payments mismatch (check M4), by payment type and installments.
-- Shows whether the gap is installment interest (customer pays more) or something else.
-- =====================================================================================
WITH item_totals AS (
    SELECT order_id, SUM(price + freight_value) AS items_value
    FROM raw.order_items GROUP BY order_id
),
payment_totals AS (
    SELECT order_id,
           SUM(payment_value) AS paid_value,
           MAX(payment_installments) AS max_installments,
           STRING_AGG(DISTINCT payment_type, '+' ORDER BY payment_type) AS payment_types
    FROM raw.order_payments GROUP BY order_id
)
SELECT CASE WHEN p.paid_value > i.items_value THEN 'paid more than items'
            ELSE 'paid less than items' END AS direction,
       p.payment_types,
       COUNT(*) AS orders,
       ROUND(AVG(p.max_installments), 1) AS avg_installments,
       SUM(p.paid_value - i.items_value) AS total_gap
FROM item_totals i
JOIN payment_totals p USING (order_id)
WHERE ABS(i.items_value - p.paid_value) > 1
GROUP BY 1, 2
ORDER BY orders DESC;

-- =====================================================================================
-- Scope and cleaning decisions (from the results above, 2026-11-16)
-- Applied by the analysis SQL in 10_ onwards. Results noted are from the full dataset.
-- =====================================================================================
--
-- Analysis population
--   D1  Orders: order_status = 'delivered' only (96,478 of 99,441). One population for
--       every question; a sale counts when it completed. Deals with O1 (orders with no
--       items are never delivered, O2 = 0), P1 (not_defined payments are all canceled)
--       and O7 (canceled orders with a delivery date).
--   D2  Window: purchases from 2017-01-01 up to (not including) 2018-09-01, by
--       order_purchase_timestamp. 20 full months. 2016 is a stub (267 delivered orders,
--       none in Nov 2016) and Sep/Oct 2018 have 20 orders, none delivered.
--       In scope after D1 + D2: 96,211 orders, 93,104 customers.
--
-- Money
--   D3  Revenue = SUM(order_items.price): product revenue (GMV) in BRL. Freight is
--       reported separately, never added in. Payments are NOT used for revenue: they are
--       not tied to products, and on 249 orders (M4) they differ from the items because
--       of credit card installment interest. Never join items and payments onto orders
--       in the same query (double counting).
--       In scope after D1 + D2 + D3: R$ 13,181,027.13.
--   D4  AOV (average order value) = revenue / number of orders.
--
-- Customers
--   D5  A customer is a customer_unique_id (customer_id is one per order). All retention,
--       repeat-purchase and RFM work uses customer_unique_id.
--   D6  Customer state = the state on that order's customer_id row (39 people appear in
--       more than one state, G1, so the state is per order, not per person).
--
-- Delivery
--   D7  Delivery time = order_delivered_customer_date - order_purchase_timestamp, in
--       days. Carrier dates are not used: 166 are before the purchase (T3) and 23 are
--       after the customer delivery (T4).
--   D8  Late = order_delivered_customer_date::date > order_estimated_delivery_date::date.
--   D9  The 8 delivered orders with no delivery date (O4) are left out of delivery-time
--       and lateness metrics, but still count for revenue.
--
-- Reviews
--   D10 One review per order: the latest by review_answer_timestamp (R1, R2). 202 orders
--       have reviews with different scores; the latest is the customer's final opinion.
--   D11 Reviews created before the purchase are dropped (R5: 74, mostly canceled orders;
--       6 delivered). Delivered orders with no review (R4: 646) are left out of review
--       questions only.
--   D12 Reviews created before delivery are KEPT (R6: 5,126). 4,777 of them (93%) are
--       on late orders and they average 1.99 stars: Olist sends the survey around the
--       estimated delivery date, so customers waiting on a late order review it before
--       it arrives. This is real behaviour and part of the late-delivery answer.
--
-- Products
--   D13 Products with no category (C1: 610, 1.3% of revenue) are labelled 'unknown'.
--   D14 The 2 untranslated categories (C2: 13 products) get a manual English name:
--       pc_gamer -> pc_gamer,
--       portateis_cozinha_e_preparadores_de_alimentos -> small_appliances_kitchen_food_prep.
--
-- Geolocation (only if mapping)
--   D15 Drop points outside Brazil's bounding box (G3: 42), then average lat/lng per zip
--       prefix (G2: many points per prefix, 261,831 exact duplicates). 157 customer zip
--       prefixes have no coordinates (G4) and are left off maps.
--
-- Ignored (no effect on the questions)
--   O3 (1 delivered order with no payment: revenue comes from items), O5/O6 (missing
--   approval/carrier dates), P2/P3 (zero-value vouchers, 0 installments), M2 (free
--   shipping is valid), C3 (weights), R3 (reused review_id: the key is review_id + order_id).
