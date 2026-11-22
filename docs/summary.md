# Executive summary: Olist e-commerce sales, Jan 2017 to Aug 2018

**Scope:** 96,211 delivered orders from 93,104 customers on the Olist Brazilian marketplace,
purchased January 2017 to August 2018 (20 full months). Revenue is product revenue in
Brazilian reais (R$), excluding freight. Definitions are below and in full in
[business_rules.md](business_rules.md).

| Revenue | Orders | Customers | Avg order value | Repeat rate | Late rate | Avg review |
|---|---|---|---|---|---|---|
| R$ 13.18M | 96,211 | 93,104 | R$ 137 | 3.0% | 6.8% | 4.16 / 5 |

## Key findings

1. **Revenue grew 2.4x, then levelled off.** Jan to Aug 2018 brought in R$ 7.22M against
   R$ 2.99M in the same months of 2017. Since January 2018 revenue has held at
   R$ 0.83M to 0.98M a month. The one clear seasonal spike is Black Friday: November 2017
   was the best month (R$ 988K, 7,289 orders).
2. **Customers almost never come back.** Only 2,789 customers (3.0%) ever placed a second
   order. In no monthly cohort did more than 0.72% return the next month, and only 1.4% to
   2.3% returned within 6 months. The Black Friday cohort was the largest (7,061 customers)
   but returned less than mid-2017 cohorts (1.54% within 6 months vs 2.29% for August
   2017). Growth has come entirely from new customers.
3. **Revenue is concentrated in a few categories.** 18 of 74 categories make 81% of revenue.
   The top 5 (health & beauty, watches & gifts, bed & bath, sports & leisure, computer
   accessories) make 40%.
4. **Late delivery is what drives bad reviews.** Late orders average 2.27 stars against 4.29
   on time, and 62% of them get a bad review (1 or 2 stars) against 9%. Ratings hold up
   until the promised date and then fall: 4.03 on the day, 3.29 at 1 to 3 days late, 2.10
   at 4 to 7 days late. 74% of late orders were reviewed before they arrived (1.84 stars),
   because the review request goes out around the promised date.
5. **The problem is broken promises, not slow delivery.** The North is slowest (Amazonas,
   26 days median) but rarely late (2.8%) because its promised dates are long. Rio de
   Janeiro has 23% of all late orders (12.1% of its 12,310 orders). The Northeast has 9% of
   orders but 18% of late orders, led by Alagoas (21.5% late). São Paulo is fastest
   (7.2 days median, 4.5% late).
6. **A small group of customers holds most of the value.** The top 20% of customers account
   for 57% of revenue. The two "big spender" segments (one order, top 40% by spend) are 30%
   of customers but 57% of revenue: 14,405 who bought in the last 6 months (29%) and 13,778
   who last bought 6 to 12 months ago (28%).

## Recommendations

1. **Run a second-order campaign aimed at recent big spenders**, for example a coupon sent
   a few weeks after delivery. If 5% of the 14,405 came back and spent what they did the
   first time, that is about R$ 193K. Measure it by the 3-month return rate (today 0.6% to
   1.5%), with a control group.
2. **Base promised delivery dates on actual carrier times in Rio de Janeiro and the
   Northeast.** Ratings follow the promise more than the speed. Bringing Rio de Janeiro
   down to the national late rate (6.8%) would have avoided about 660 late orders.
3. **Send the review request after delivery, not on the promised date.** Late orders
   reviewed after arrival average 3.53 stars against 1.84 when reviewed while still
   waiting. Warn customers early when an order is going to be late.
4. **Test a win-back offer for the 13,778 older big spenders** before spending on new
   customer acquisition, since growth has stalled in 2018.

## KPI definitions

| KPI | Definition |
|---|---|
| Revenue | Sum of item prices on delivered orders (product revenue). Freight and payments excluded. |
| Avg order value | Revenue / orders. |
| Customer | One `customer_unique_id` (a person), not the per-order `customer_id`. |
| Repeat rate | Customers with 2+ orders / all customers. |
| Cohort return rate | Share of a first-order month's customers who order again within N months. |
| Late order | Delivered after the promised (estimated) date, compared by date. |
| Late rate | Late orders / orders with a delivery date. |
| Avg review / bad review | Latest review per order; bad = 1 or 2 stars. |
| RFM segment | Recency and spend quintiles per customer (frequency is a repeat flag, since 97% order once). |

## Limitations

- Only one full year of data, so seasonality beyond Black Friday cannot be confirmed.
- No cost or margin data: recommendations are sized in revenue, not profit.
- Later cohorts have had less time to return; return rates only compare cohorts with the
  full 3 or 6 months of follow-up.
- Olist is a marketplace, so delivery performance mixes many sellers and carriers.

Dashboard: [overview](dashboard_overview.png), [customers](dashboard_customers.png),
[delivery](dashboard_delivery.png).
