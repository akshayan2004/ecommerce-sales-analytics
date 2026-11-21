-- 12_category_pareto.sql
-- Q3: Which product categories drive most of the revenue? (Pareto)
--
-- Run:  docker compose exec db psql -U analyst -d olist -f /sql/12_category_pareto.sql
--
-- Rules (docs/business_rules.md): D1 delivered only, D2 window 2017-01 to 2018-08,
-- D3 revenue = SUM(order_items.price), D13/D14 category naming. Section 6 defines
-- category and revenue share.
--
-- Output: one row per category (74 rows), ranked by revenue, with orders, items, revenue,
-- revenue share and cumulative share (the Pareto curve).
-- Check: SUM(revenue) = 13,181,027.13 (same as query 10); rank 1 health_beauty
--        R$ 1,229,557.50 (9.33%); 18 categories reach 80% (rank 17 computers 79.69%,
--        rank 18 pet_shop 81.29%); unknown rank 21, R$ 170,660.74, 1,390 orders.
-- Note: SUM(orders) over all rows is more than 96,211 because an order with items from
-- two categories is counted once in each.

WITH filtered_orders AS (
    SELECT o.order_id
    FROM raw.orders o
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-09-01'
),

items AS (
    -- Start from order_items (where revenue lives); never join payments (D3).
    -- LEFT JOINs: an inner join to category_translation would drop the 610 products with
    -- no category and the 2 untranslated categories, and their revenue would vanish.
    SELECT
        oi.order_id,
        oi.price,
        CASE
            WHEN p.product_category_name = 'pc_gamer'
                THEN 'pc_gamer'
            WHEN p.product_category_name = 'portateis_cozinha_e_preparadores_de_alimentos'
                THEN 'small_appliances_kitchen_food_prep'
            WHEN p.product_category_name IS NULL
                THEN 'unknown'
            ELSE ct.product_category_name_english
        END AS category
    FROM filtered_orders fo
    JOIN raw.order_items oi ON oi.order_id = fo.order_id
    JOIN raw.products p ON p.product_id = oi.product_id
    LEFT JOIN raw.category_translation ct
           ON ct.product_category_name = p.product_category_name
),

category_revenue AS (
    SELECT
        category,
        COUNT(DISTINCT order_id) AS orders,
        COUNT(*) AS items,
        SUM(price) AS revenue
    FROM items
    GROUP BY category
)

-- ROW_NUMBER gives unique ranks even on ties (RANK would repeat a number); no ties here.
-- ROWS frame: with the default RANGE frame, tied revenues would share one running total.
SELECT
    ROW_NUMBER() OVER w AS revenue_rank,
    category,
    orders,
    items,
    revenue,
    ROUND(revenue / SUM(revenue) OVER () * 100, 2) AS revenue_share_pct,
    ROUND(SUM(revenue) OVER (w ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
          / SUM(revenue) OVER () * 100, 2) AS cumulative_pct
FROM category_revenue
WINDOW w AS (ORDER BY revenue DESC, category)
ORDER BY revenue_rank;
