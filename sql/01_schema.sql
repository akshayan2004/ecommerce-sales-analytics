-- 01_schema.sql
-- Tables for the raw Olist CSVs, one table per file, in schema `raw`.
-- Raw data is loaded as-is (src/load.py); cleaning and business rules live in later
-- files so the source data is never modified.
--
-- Rebuilds from scratch every time: drops schema `raw` and everything in it.
--
-- Key decisions (from profiling the CSVs):
--   * Zip code prefixes are TEXT: they have leading zeros ("01037").
--   * Money is NUMERIC(10,2): exact cents, no floating-point rounding.
--   * order_reviews: review_id is NOT unique (814 repeats, 547 orders have >1 review),
--     so the key is (review_id, order_id).
--   * geolocation: ~1M rows for ~19k zip prefixes (many points per prefix), so no key.
--   * products -> category_translation has no foreign key: 2 categories lack a
--     translation and 610 products have no category.
--   * Two misspelled source columns are renamed: product_name_lenght and
--     product_description_lenght become *_length (mapping in src/load.py).

DROP SCHEMA IF EXISTS raw CASCADE;
CREATE SCHEMA raw;

CREATE TABLE raw.category_translation (
    product_category_name         TEXT PRIMARY KEY,
    product_category_name_english TEXT NOT NULL
);

CREATE TABLE raw.customers (
    customer_id              TEXT PRIMARY KEY,   -- one per ORDER, not per person
    customer_unique_id       TEXT NOT NULL,      -- the actual person
    customer_zip_code_prefix TEXT NOT NULL,
    customer_city            TEXT NOT NULL,
    customer_state           CHAR(2) NOT NULL
);

CREATE TABLE raw.sellers (
    seller_id              TEXT PRIMARY KEY,
    seller_zip_code_prefix TEXT NOT NULL,
    seller_city            TEXT NOT NULL,
    seller_state           CHAR(2) NOT NULL
);

CREATE TABLE raw.products (
    product_id                 TEXT PRIMARY KEY,
    product_category_name      TEXT,
    product_name_length        INTEGER,
    product_description_length INTEGER,
    product_photos_qty         INTEGER,
    product_weight_g           INTEGER,
    product_length_cm          INTEGER,
    product_height_cm          INTEGER,
    product_width_cm           INTEGER
);

CREATE TABLE raw.geolocation (
    geolocation_zip_code_prefix TEXT NOT NULL,
    geolocation_lat             DOUBLE PRECISION NOT NULL,
    geolocation_lng             DOUBLE PRECISION NOT NULL,
    geolocation_city            TEXT NOT NULL,
    geolocation_state           CHAR(2) NOT NULL
);

CREATE TABLE raw.orders (
    order_id                      TEXT PRIMARY KEY,
    customer_id                   TEXT NOT NULL REFERENCES raw.customers,
    order_status                  TEXT NOT NULL,
    order_purchase_timestamp      TIMESTAMP NOT NULL,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP NOT NULL
);

CREATE TABLE raw.order_items (
    order_id            TEXT NOT NULL REFERENCES raw.orders,
    order_item_id       SMALLINT NOT NULL,       -- 1, 2, 3... within the order
    product_id          TEXT NOT NULL REFERENCES raw.products,
    seller_id           TEXT NOT NULL REFERENCES raw.sellers,
    shipping_limit_date TIMESTAMP NOT NULL,
    price               NUMERIC(10,2) NOT NULL,
    freight_value       NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE raw.order_payments (
    order_id             TEXT NOT NULL REFERENCES raw.orders,
    payment_sequential   SMALLINT NOT NULL,      -- an order can be paid in several parts
    payment_type         TEXT NOT NULL,
    payment_installments SMALLINT NOT NULL,
    payment_value        NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE raw.order_reviews (
    review_id               TEXT NOT NULL,
    order_id                TEXT NOT NULL REFERENCES raw.orders,
    review_score            SMALLINT NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP NOT NULL,
    review_answer_timestamp TIMESTAMP NOT NULL,
    PRIMARY KEY (review_id, order_id)
);

-- Indexes on the columns used for joins and lookups.
CREATE INDEX ON raw.customers (customer_unique_id);
CREATE INDEX ON raw.orders (customer_id);
CREATE INDEX ON raw.orders (order_purchase_timestamp);
CREATE INDEX ON raw.order_items (product_id);
CREATE INDEX ON raw.order_items (seller_id);
CREATE INDEX ON raw.order_reviews (order_id);
CREATE INDEX ON raw.products (product_category_name);
CREATE INDEX ON raw.geolocation (geolocation_zip_code_prefix);
