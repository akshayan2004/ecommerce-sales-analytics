# Business rules and KPI definitions

The single source of truth for what each number in this project means. Every analysis
file (`sql/10_` onwards), the RFM notebook and the dashboard follow these rules. Rule IDs
(D1 to D15) match the decisions at the bottom of `sql/02_quality_checks.sql`, where the
reasoning and the check results behind each one are recorded.

## 1. Analysis population

| Rule | Definition | Why |
|---|---|---|
| **D1** Orders | `order_status = 'delivered'` only. | A sale counts when it completed. Canceled and unavailable orders mostly have no items, and orders still in transit may yet be canceled. |
| **D2** Window | `order_purchase_timestamp >= '2017-01-01' AND < '2018-09-01'`: 20 full months. | 2016 is a stub (267 delivered orders, none in Nov 2016). Sep and Oct 2018 have 20 orders, none delivered. |

In scope after D1 and D2: **96,211 orders, 93,104 customers, R$ 13,181,027.13 revenue.**

```sql
-- In-scope orders: start every analysis from this
SELECT o.*
FROM raw.orders o
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= DATE '2017-01-01'
  AND o.order_purchase_timestamp <  DATE '2018-09-01'
```

Time is always grouped by **purchase** month: `DATE_TRUNC('month', order_purchase_timestamp)`.

## 2. Money

| KPI | Definition | Notes |
|---|---|---|
| **Revenue** (D3) | `SUM(order_items.price)` over in-scope orders. Product revenue (GMV) in R$. | Freight is never added in. Payments are never used: they include card installment interest and are not tied to products. |
| **Freight** | `SUM(order_items.freight_value)`. | Reported separately from revenue when needed. |
| **Orders** | `COUNT(DISTINCT order_id)` of in-scope orders. | |
| **AOV** (D4) | Revenue / Orders. | Average order value, in R$. |
| **Items per order** | `COUNT(*)` of `order_items` / Orders. | Two units of one product are two item rows. |

**Never join `order_items` and `order_payments` onto orders in the same query.** An order
with 2 items and 2 payments becomes 4 rows and its revenue is counted twice. If both are
needed, aggregate each to one row per order first, then join.

## 3. Customers

| KPI | Definition | Notes |
|---|---|---|
| **Customer** (D5) | One `customer_unique_id`. | `customer_id` is one per order: counting it makes every order look like a new customer. |
| **Customers** | `COUNT(DISTINCT customer_unique_id)` over in-scope orders. | |
| **Repeat customer** | A customer with 2 or more in-scope orders. | |
| **Repeat rate** | Repeat customers / Customers. | |
| **Cohort** | The month of a customer's first in-scope order. | |
| **Retention, month k** | Share of a cohort's customers with at least one order in cohort month + k. | Month 0 is always 100%. |
| **Customer state** (D6) | `customer_state` on the order's own `customer_id` row. | 39 people ordered from more than one state, so state belongs to the order, not the person. |

## 4. Delivery

| KPI | Definition | Notes |
|---|---|---|
| **Delivery days** (D7) | `order_delivered_customer_date - order_purchase_timestamp`, in days (`EXTRACT(EPOCH FROM ...) / 86400`). | Carrier hand-off dates are unreliable and not used. |
| **Late order** (D8) | `order_delivered_customer_date::date > order_estimated_delivery_date::date` | Compared by date: arriving on the promised day is on time. |
| **Late rate** | Late orders / orders with a delivery date. | |
| **Exclusions** (D9) | The 8 delivered orders with no delivery date are left out of delivery metrics only. | They still count for revenue, orders and customers. |

Prefer the median over the mean for delivery days: the distribution has a long tail
(median 10.2 days, p99 46 days, max 210 days, full dataset).

## 5. Reviews

| KPI | Definition | Notes |
|---|---|---|
| **Order review** (D10) | One review per order: the latest by `review_answer_timestamp`. | 547 orders have several reviews and 202 of them disagree. The latest is the customer's final opinion. |
| **Dropped** (D11) | Reviews created before the purchase (74). | Impossible timing. Only 6 are on delivered orders. |
| **Kept** (D12) | Reviews created before delivery (5,126). | Olist sends the survey near the estimated date, so customers waiting on late orders review before arrival. Real behaviour, central to the late-delivery question. |
| **Average score** | `AVG(review_score)` over in-scope orders that have a review. | 646 delivered orders have no review and are left out of review metrics only. |
| **Bad review** | `review_score <= 2`. | |

```sql
-- Latest review per order
SELECT DISTINCT ON (order_id) order_id, review_score
FROM raw.order_reviews
ORDER BY order_id, review_answer_timestamp DESC
```

## 6. Products and categories

| Rule | Definition |
|---|---|
| **Category** (D13, D14) | `category_translation.product_category_name_english`. The 2 untranslated categories get a manual name: `pc_gamer` stays `pc_gamer`, `portateis_cozinha_e_preparadores_de_alimentos` becomes `small_appliances_kitchen_food_prep`. Products with no category are `unknown` (610 products, 1.3% of revenue). |
| **Category revenue share** | Category revenue / total revenue. Pareto: sort descending, running total with `SUM() OVER (ORDER BY ...)`. |

## 7. Geolocation (maps only)

| Rule | Definition |
|---|---|
| **Coordinates** (D15) | Drop the 42 points outside Brazil's bounding box (lat -34 to 6, lng -74 to -34), then average lat and lng per zip prefix. Join on `customer_zip_code_prefix` or `seller_zip_code_prefix`. 157 customer prefixes have no coordinates and are left off maps. |

## 8. RFM segmentation

Per customer (`customer_unique_id`), over in-scope orders:

| Measure | Definition |
|---|---|
| **Recency** | Days from the customer's last order to the reference date. |
| **Frequency** | Number of in-scope orders. |
| **Monetary** | The customer's revenue (sum of item prices). |

Reference date: 2018-09-01, the day after the window ends. Implemented in
`notebooks/rfm_segmentation.ipynb`.

| Score | Definition |
|---|---|
| **R score** 1-5 | Recency quintiles (`pd.qcut` on values), 5 = most recent. |
| **M score** 1-5 | Monetary quintiles, 5 = biggest spender. |
| **Repeat flag** | Frequency >= 2. Frequency is not quintiled: 97% of customers have 1 order. |

Segments, first match wins:

| Segment | Rule |
|---|---|
| Champions | repeat, R 4-5 |
| Loyal, lapsing | repeat, R 1-3 |
| Promising big spenders | one-time, R 4-5, M 4-5 |
| New low spenders | one-time, R 4-5, M 1-3 |
| At-risk big spenders | one-time, R 2-3, M 4-5 |
| Hibernating | one-time, R 2-3, M 1-3 |
| Lost | one-time, R 1 |
