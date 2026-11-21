# Schema: `raw`

The 9 Olist tables as loaded by `src/load.py` (definitions in `sql/01_schema.sql`).

- Solid line: foreign key enforced by the schema.
- Dashed line: join by value only, no foreign key.

```mermaid
erDiagram
  customers ||--|| orders : "customer_id"
  orders ||--o{ order_items : "order_id"
  orders ||--o{ order_payments : "order_id"
  orders ||--o{ order_reviews : "order_id"
  products ||--o{ order_items : "product_id"
  sellers ||--o{ order_items : "seller_id"
  category_translation |o..o{ products : "product_category_name"
  geolocation }o..o{ customers : "zip_code_prefix"
  geolocation }o..o{ sellers : "zip_code_prefix"

  customers {
    text customer_id PK "one per order"
    text customer_unique_id "the real person"
    text customer_zip_code_prefix
    text customer_city
    char2 customer_state
  }
  orders {
    text order_id PK
    text customer_id FK
    text order_status
    timestamp order_purchase_timestamp
    timestamp order_approved_at
    timestamp order_delivered_carrier_date
    timestamp order_delivered_customer_date
    timestamp order_estimated_delivery_date
  }
  order_items {
    text order_id PK,FK
    smallint order_item_id PK "1, 2, 3 within order"
    text product_id FK
    text seller_id FK
    timestamp shipping_limit_date
    numeric price "revenue source"
    numeric freight_value
  }
  order_payments {
    text order_id PK,FK
    smallint payment_sequential PK
    text payment_type
    smallint payment_installments
    numeric payment_value
  }
  order_reviews {
    text review_id PK
    text order_id PK,FK
    smallint review_score "1 to 5"
    text review_comment_title
    text review_comment_message
    timestamp review_creation_date
    timestamp review_answer_timestamp
  }
  products {
    text product_id PK
    text product_category_name
    int product_name_length
    int product_description_length
    int product_photos_qty
    int product_weight_g
    int product_length_cm
    int product_height_cm
    int product_width_cm
  }
  sellers {
    text seller_id PK
    text seller_zip_code_prefix
    text seller_city
    char2 seller_state
  }
  category_translation {
    text product_category_name PK
    text product_category_name_english
  }
  geolocation {
    text geolocation_zip_code_prefix
    float geolocation_lat
    float geolocation_lng
    text geolocation_city
    char2 geolocation_state
  }
```

## Reading the joins

- `customers` to `orders` is 1:1 in this data (99,441 rows each): Olist issues a new
  `customer_id` per order. Group by `customer_unique_id` to find repeat buyers (96,096 people).
- An order can have many items, payments and reviews. Joining items and payments onto
  orders in the same query multiplies rows and double-counts revenue. Revenue comes from
  `order_items.price` only.

## Why some links have no foreign key

- `products` to `category_translation`: 610 products have no category and 2 categories
  have no English translation, so a foreign key would reject real rows.
- `geolocation` has no primary key: about 1M points, many per zip prefix. Average lat/lng
  per prefix before joining to `customers` or `sellers`.
