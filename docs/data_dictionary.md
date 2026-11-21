# Data dictionary: schema `raw`

Every column of the 9 Olist tables as loaded by `src/load.py` (DDL in `sql/01_schema.sql`,
relationships in [`schema.md`](schema.md)). Counts are for the full dataset, before any
scope rule from [`business_rules.md`](business_rules.md) is applied.

Conventions:
- **Key:** `PK` primary key, `FK` foreign key (enforced), `(join)` joinable by value, no FK.
- **Nulls:** number of NULL values; `-` means the column is `NOT NULL`.
- Money is in Brazilian reais (BRL, R$). Timestamps have no time zone (Brazil local time).
- IDs are 32-character hex hashes (anonymized by Olist). They carry no meaning.

## orders

One row per order. 99,441 rows. Purchases from 2016-09-04 to 2018-10-17.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `order_id` | text | PK | - | Order identifier. |
| `customer_id` | text | FK `customers` | - | The order's customer row. One per order, not per person. |
| `order_status` | text | | - | `delivered` 96,478; `shipped` 1,107; `canceled` 625; `unavailable` 609; `invoiced` 314; `processing` 301; `created` 5; `approved` 2. |
| `order_purchase_timestamp` | timestamp | | - | When the customer placed the order. The date used for all time analysis. |
| `order_approved_at` | timestamp | | 160 | When payment was approved. |
| `order_delivered_carrier_date` | timestamp | | 1,783 | When the seller handed the order to the carrier. Unreliable: 166 are before the purchase. Not used. |
| `order_delivered_customer_date` | timestamp | | 2,965 | When the customer received the order. 8 delivered orders lack it. |
| `order_estimated_delivery_date` | timestamp | | - | Delivery date promised at purchase. Date only (time is always 00:00). |

## order_items

One row per item within an order. 112,650 rows. 9,803 orders have more than one item
(max 21).

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `order_id` | text | PK, FK `orders` | - | The order. |
| `order_item_id` | smallint | PK | - | Item number within the order: 1, 2, 3... Two units of the same product are two rows. |
| `product_id` | text | FK `products` | - | Product sold. |
| `seller_id` | text | FK `sellers` | - | Seller who fulfils the item. One order can involve several sellers. |
| `shipping_limit_date` | timestamp | | - | Deadline for the seller to hand the item to the carrier. |
| `price` | numeric(10,2) | | - | Item price in R$, excluding freight. R$0.85 to R$6,735.00, average R$120.65. **The revenue source.** |
| `freight_value` | numeric(10,2) | | - | Shipping charged for this item in R$. R$0.00 to R$409.68 (383 items ship free). |

## order_payments

One row per payment within an order. 103,886 rows. 2,961 orders have more than one payment
(for example card plus voucher).

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `order_id` | text | PK, FK `orders` | - | The order. |
| `payment_sequential` | smallint | PK | - | Payment number within the order (up to 29). |
| `payment_type` | text | | - | `credit_card` 76,795; `boleto` 19,784 (Brazilian bank slip); `voucher` 5,775; `debit_card` 1,529; `not_defined` 3. |
| `payment_installments` | smallint | | - | Number of monthly installments, 0 to 24. 0 appears twice and should be 1. |
| `payment_value` | numeric(10,2) | | - | Amount paid in R$, R$0.00 to R$13,664.08. Includes card installment interest, so it can exceed price + freight. **Not used for revenue.** |

## order_reviews

One row per review and order. 99,224 rows. Created 2016-10-02 to 2018-08-31.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `review_id` | text | PK | - | Review identifier. Not unique alone: 789 are reused across several orders. |
| `order_id` | text | PK, FK `orders` | - | The order reviewed. 547 orders have more than one review. |
| `review_score` | smallint | | - | 1 to 5 stars (enforced by a CHECK). 5: 57,328; 4: 19,142; 3: 8,179; 2: 3,151; 1: 11,424. |
| `review_comment_title` | text | | 87,656 | Optional title, in Portuguese. |
| `review_comment_message` | text | | 58,247 | Optional comment, in Portuguese. |
| `review_creation_date` | timestamp | | - | When Olist sent the survey (around the estimated delivery date). Date only for all but 85 rows. |
| `review_answer_timestamp` | timestamp | | - | When the customer answered. Used to pick the latest review. |

## customers

One row per `customer_id`, which means one row per order. 99,441 rows, 96,096 distinct people.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `customer_id` | text | PK | - | A new value for every order. Joins to `orders.customer_id`. **Never count customers with it.** |
| `customer_unique_id` | text | | - | The actual person. Repeats when someone orders again. Use for customer counts, retention and RFM. |
| `customer_zip_code_prefix` | text | (join) `geolocation` | - | First 5 digits of the delivery postal code (CEP). Stored as text to keep leading zeros. 14,994 distinct. |
| `customer_city` | text | | - | Delivery city, lowercase. 4,119 distinct. |
| `customer_state` | char(2) | | - | Delivery state code (SP, RJ, MG...). All 27 Brazilian states present. |

## products

One row per product. 32,951 rows.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `product_id` | text | PK | - | Product identifier. |
| `product_category_name` | text | (join) `category_translation` | 610 | Category in Portuguese. 73 distinct, 2 with no translation. |
| `product_name_length` | integer | | 610 | Characters in the product name (renamed from the source's `product_name_lenght`). |
| `product_description_length` | integer | | 610 | Characters in the description (renamed from `product_description_lenght`). |
| `product_photos_qty` | integer | | 610 | Number of listing photos. |
| `product_weight_g` | integer | | 2 | Weight in grams. |
| `product_length_cm` | integer | | 2 | Package length in cm. |
| `product_height_cm` | integer | | 2 | Package height in cm. |
| `product_width_cm` | integer | | 2 | Package width in cm. |

The same 610 products are missing the category, name, description and photo fields.

## sellers

One row per seller. 3,095 rows.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `seller_id` | text | PK | - | Seller identifier. |
| `seller_zip_code_prefix` | text | (join) `geolocation` | - | First 5 digits of the seller's postal code. |
| `seller_city` | text | | - | Seller city. 611 distinct. |
| `seller_state` | char(2) | | - | Seller state code. 23 states. |

## category_translation

Portuguese to English category names. 71 rows.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `product_category_name` | text | PK | - | Category in Portuguese, matches `products.product_category_name`. |
| `product_category_name_english` | text | | - | Category in English. |

Missing: `pc_gamer` and `portateis_cozinha_e_preparadores_de_alimentos` (translated by
rule D14).

## geolocation

Coordinates per postal code prefix. 1,000,163 rows, 19,015 distinct prefixes. No primary
key: there are many points per prefix and 261,831 exact duplicate rows.

| Column | Type | Key | Nulls | Description |
|---|---|---|---|---|
| `geolocation_zip_code_prefix` | text | (join) | - | First 5 digits of a postal code. |
| `geolocation_lat` | double precision | | - | Latitude. 42 points fall outside Brazil. |
| `geolocation_lng` | double precision | | - | Longitude. |
| `geolocation_city` | text | | - | City name, inconsistent spelling ("sao paulo" vs "são paulo"). |
| `geolocation_state` | char(2) | | - | State code. |
