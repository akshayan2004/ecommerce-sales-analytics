# Data quality log

Every issue found in the raw Olist data, what it affects and how it is handled. Produced by
`sql/02_quality_checks.sql` (Part 1). Rule IDs link to
[`business_rules.md`](business_rules.md).

Re-run the checks:

```bash
docker compose exec db psql -U analyst -d olist -f /sql/02_quality_checks.sql
```

**Last run: 2026-11-21, full dataset. All 6 `error` checks pass.**

Levels:
- `error`: must be 0 for the analysis to be trusted.
- `warn`: a real issue, handled by a scope or cleaning rule.
- `info`: worth knowing, no action needed.

## Enforced by the schema at load time

These cannot fail silently: `src/load.py` runs in one transaction and rolls back the whole
load if any row breaks them.

| Rule | Tables |
|---|---|
| Primary keys (no duplicate rows) | all except `geolocation` |
| Foreign keys (no orphaned rows) | `orders`, `order_items`, `order_payments`, `order_reviews` |
| `NOT NULL` on required columns | all |
| `review_score BETWEEN 1 AND 5` | `order_reviews` |
| Row counts match the CSVs | all (checked by `load.py` after loading) |

## Errors (must be 0)

| Check | Table | Rule | Result |
|---|---|---|---|
| O2 | orders | Delivered orders have at least one item | 0, pass |
| T1 | orders | Not approved before purchase | 0, pass |
| T2 | orders | Not delivered before purchase | 0, pass |
| T5 | orders | Estimated delivery not before purchase | 0, pass |
| M1 | order_items | Price above 0 | 0, pass |
| M3 | order_items | Freight not negative | 0, pass |

## Issues handled by a rule

| Check | Table | Finding | Count | Impact | Handling |
|---|---|---|---|---|---|
| O1 | orders | Orders with no items | 775 | No revenue to attribute. | D1: none are delivered (O2 = 0), so the delivered-only scope removes them. |
| O4 | orders | Delivered orders with no customer delivery date | 8 | Delivery time unknown. | D9: left out of delivery metrics only. |
| T3 | orders | Handed to carrier before purchase (up to 171 days early) | 166 | Carrier dates unreliable. | D7: carrier dates not used. |
| T4 | orders | Delivered to customer before handed to carrier | 23 | Same. | D7. |
| M4 | orders | Payments and items (price + freight) differ by more than R$1 | 249 | Payments total R$165k more than items over the full dataset: about R$3k is card installment interest on these 249 orders; most of the rest is payments on canceled or unavailable orders with no items. | D3: revenue comes from item prices only. |
| P1 | order_payments | `payment_type = 'not_defined'` | 3 | Unknown method. | D1: all on canceled orders, outside scope. |
| R1 | order_reviews | Orders with more than one review | 547 | Joining reviews onto orders duplicates rows. | D10: keep the latest review per order. |
| R2 | order_reviews | ...of which the scores disagree | 202 | Which score counts? | D10: the latest is the final opinion. |
| R5 | order_reviews | Review created before the purchase | 74 | Impossible timing. | D11: dropped. |
| C1 | products | Products with no category | 610 | 1.3% of revenue has no category. | D13: labelled `unknown`. |
| C2 | products | Category has no English translation | 13 products, 2 categories | Missing labels. | D14: manual translation. |
| G3 | geolocation | Points outside Brazil | 42 | Wrong map points. | D15: dropped before averaging. |

## Known, no action needed

| Check | Table | Finding | Count | Why it is fine |
|---|---|---|---|---|
| O3 | orders | Order with no payment record | 1 | Delivered, but revenue comes from items. |
| O5 | orders | Delivered orders with no approval date | 14 | Approval date not used. |
| O6 | orders | Delivered orders with no carrier date | 2 | Carrier date not used. |
| O7 | orders | Not delivered but has a customer delivery date | 6 | Outside scope (D1). |
| M2 | order_items | Items with free shipping (freight 0) | 383 | Valid business case. |
| P2 | order_payments | Payments of R$0 | 9 | Zero-value vouchers; payments not used for revenue. |
| P3 | order_payments | 0 installments (should be at least 1) | 2 | Installments not analysed. |
| R3 | order_reviews | `review_id` reused across orders | 789 | The key is `review_id` + `order_id`, so no duplicates. |
| R4 | orders | Delivered orders with no review | 646 | Left out of review metrics only (D11). |
| R6 | order_reviews | Review created before delivery | 5,126 | Kept on purpose (D12): 93% are late orders, average 1.99 stars. A finding, not an error. |
| C3 | products | Missing or zero weight | 6 | Weight not analysed. |
| G1 | customers | People seen in more than one state | 39 | State is taken per order (D6). |
| G2 | geolocation | Exact duplicate rows | 261,831 | Averaged per zip prefix (D15). |
| G4 | customers | Customer zip prefixes with no coordinates | 157 | Left off maps (D15). |

## Time coverage

Purchases run from 2016-09-04 to 2018-10-17, but the ends are thin: 2016 has 267
delivered orders and no orders at all in Nov 2016, and Sep and Oct 2018 have 20 orders
with none delivered. Rule D2 keeps the 20 full months from Jan 2017 to Aug 2018. Part 2 of
the checks file lists orders per month.
