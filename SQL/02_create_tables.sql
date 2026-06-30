-- ============================================================================
-- File: 02_create_tables.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Creates all normalized tables with proper data types and PKs.
--              Tables are ordered by dependency (parent tables first).
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

-- Ensure we're working in the correct schema
SET search_path TO ecommerce, public;

-- ============================================================================
-- TABLE 1: product_categories
-- Lookup table for product category name translations.
-- This is the smallest and most independent table — no FK dependencies.
-- ============================================================================

DROP TABLE IF EXISTS product_categories CASCADE;

CREATE TABLE product_categories (
    category_name           VARCHAR(100)    PRIMARY KEY,
    category_name_english   VARCHAR(100)    NOT NULL
);

COMMENT ON TABLE product_categories IS 'Lookup table mapping Portuguese product category names to English translations';
COMMENT ON COLUMN product_categories.category_name IS 'Product category name in Portuguese (PK)';
COMMENT ON COLUMN product_categories.category_name_english IS 'Product category name in English';

-- ============================================================================
-- TABLE 2: customers
-- Each row represents a unique customer_id tied to an order.
-- customer_unique_id groups repeat buyers across orders.
-- ============================================================================

DROP TABLE IF EXISTS customers CASCADE;

CREATE TABLE customers (
    customer_id                 VARCHAR(32)     PRIMARY KEY,
    customer_unique_id          VARCHAR(32)     NOT NULL,
    customer_zip_code_prefix    VARCHAR(5)      NOT NULL,
    customer_city               VARCHAR(100)    NOT NULL,
    customer_state              CHAR(2)         NOT NULL
);

COMMENT ON TABLE customers IS 'Customer profiles linked to orders; customer_unique_id identifies repeat buyers';
COMMENT ON COLUMN customers.customer_id IS 'Unique customer key for each order (PK)';
COMMENT ON COLUMN customers.customer_unique_id IS 'Unique identifier for a real customer across multiple orders';
COMMENT ON COLUMN customers.customer_zip_code_prefix IS 'First 5 digits of the customer zip code';
COMMENT ON COLUMN customers.customer_city IS 'Customer city name';
COMMENT ON COLUMN customers.customer_state IS 'Customer state abbreviation (2-letter code)';

-- ============================================================================
-- TABLE 3: sellers
-- Marketplace sellers who fulfill orders.
-- ============================================================================

DROP TABLE IF EXISTS sellers CASCADE;

CREATE TABLE sellers (
    seller_id                   VARCHAR(32)     PRIMARY KEY,
    seller_zip_code_prefix      VARCHAR(5)      NOT NULL,
    seller_city                 VARCHAR(100)    NOT NULL,
    seller_state                CHAR(2)         NOT NULL
);

COMMENT ON TABLE sellers IS 'Marketplace sellers who fulfill customer orders';
COMMENT ON COLUMN sellers.seller_id IS 'Unique seller identifier (PK)';
COMMENT ON COLUMN sellers.seller_zip_code_prefix IS 'First 5 digits of seller zip code';
COMMENT ON COLUMN sellers.seller_city IS 'Seller city name';
COMMENT ON COLUMN sellers.seller_state IS 'Seller state abbreviation (2-letter code)';

-- ============================================================================
-- TABLE 4: geolocation
-- Brazilian zip code coordinates. Multiple lat/lng per zip code.
-- Uses a surrogate SERIAL PK because zip codes are not unique.
-- ============================================================================

DROP TABLE IF EXISTS geolocation CASCADE;

CREATE TABLE geolocation (
    geo_id                          SERIAL          PRIMARY KEY,
    geolocation_zip_code_prefix     VARCHAR(5)      NOT NULL,
    geolocation_lat                 DOUBLE PRECISION NOT NULL,
    geolocation_lng                 DOUBLE PRECISION NOT NULL,
    geolocation_city                VARCHAR(100)    NOT NULL,
    geolocation_state               CHAR(2)         NOT NULL
);

COMMENT ON TABLE geolocation IS 'Geographic coordinates for Brazilian zip codes; multiple rows per zip code';
COMMENT ON COLUMN geolocation.geo_id IS 'Surrogate primary key (auto-increment)';
COMMENT ON COLUMN geolocation.geolocation_zip_code_prefix IS 'First 5 digits of zip code';
COMMENT ON COLUMN geolocation.geolocation_lat IS 'Latitude coordinate';
COMMENT ON COLUMN geolocation.geolocation_lng IS 'Longitude coordinate';

-- ============================================================================
-- TABLE 5: products
-- Product catalog. FK to product_categories for category lookup.
-- ============================================================================

DROP TABLE IF EXISTS products CASCADE;

CREATE TABLE products (
    product_id                  VARCHAR(32)     PRIMARY KEY,
    product_category_name       VARCHAR(100),
    product_name_length         SMALLINT,
    product_description_length  SMALLINT,
    product_photos_qty          SMALLINT,
    product_weight_g            INTEGER,
    product_length_cm           SMALLINT,
    product_height_cm           SMALLINT,
    product_width_cm            SMALLINT
);

COMMENT ON TABLE products IS 'Product catalog with dimensions, weight, and category';
COMMENT ON COLUMN products.product_id IS 'Unique product identifier (PK)';
COMMENT ON COLUMN products.product_category_name IS 'Category name in Portuguese (FK to product_categories)';
COMMENT ON COLUMN products.product_name_length IS 'Character count of the product name';
COMMENT ON COLUMN products.product_description_length IS 'Character count of the product description';
COMMENT ON COLUMN products.product_photos_qty IS 'Number of product photos published';
COMMENT ON COLUMN products.product_weight_g IS 'Product weight in grams';

-- ============================================================================
-- TABLE 6: orders
-- Master order table. Each order belongs to one customer.
-- Contains order lifecycle timestamps.
-- ============================================================================

DROP TABLE IF EXISTS orders CASCADE;

CREATE TABLE orders (
    order_id                        VARCHAR(32)     PRIMARY KEY,
    customer_id                     VARCHAR(32)     NOT NULL,
    order_status                    VARCHAR(20)     NOT NULL,
    order_purchase_timestamp        TIMESTAMP       NOT NULL,
    order_approved_at               TIMESTAMP,
    order_delivered_carrier_date    TIMESTAMP,
    order_delivered_customer_date   TIMESTAMP,
    order_estimated_delivery_date   TIMESTAMP
);

COMMENT ON TABLE orders IS 'Master order table with lifecycle timestamps and status';
COMMENT ON COLUMN orders.order_id IS 'Unique order identifier (PK)';
COMMENT ON COLUMN orders.customer_id IS 'FK to customers table';
COMMENT ON COLUMN orders.order_status IS 'Order status: delivered, shipped, canceled, etc.';
COMMENT ON COLUMN orders.order_purchase_timestamp IS 'Timestamp when the customer placed the order';
COMMENT ON COLUMN orders.order_approved_at IS 'Timestamp when payment was approved';
COMMENT ON COLUMN orders.order_delivered_carrier_date IS 'Timestamp when order was handed to carrier';
COMMENT ON COLUMN orders.order_delivered_customer_date IS 'Timestamp when customer received the order';
COMMENT ON COLUMN orders.order_estimated_delivery_date IS 'Estimated delivery date shown at purchase';

-- ============================================================================
-- TABLE 7: order_items
-- Junction table: one order can have multiple items.
-- Composite PK (order_id, order_item_id) since item_id is sequential per order.
-- ============================================================================

DROP TABLE IF EXISTS order_items CASCADE;

CREATE TABLE order_items (
    order_id            VARCHAR(32)     NOT NULL,
    order_item_id       SMALLINT        NOT NULL,
    product_id          VARCHAR(32)     NOT NULL,
    seller_id           VARCHAR(32)     NOT NULL,
    shipping_limit_date TIMESTAMP       NOT NULL,
    price               NUMERIC(10,2)   NOT NULL,
    freight_value       NUMERIC(10,2)   NOT NULL,

    PRIMARY KEY (order_id, order_item_id)
);

COMMENT ON TABLE order_items IS 'Order line items — each row is one product in an order';
COMMENT ON COLUMN order_items.order_id IS 'FK to orders table (part of composite PK)';
COMMENT ON COLUMN order_items.order_item_id IS 'Sequential item number within the order (part of composite PK)';
COMMENT ON COLUMN order_items.product_id IS 'FK to products table';
COMMENT ON COLUMN order_items.seller_id IS 'FK to sellers table — the seller fulfilling this item';
COMMENT ON COLUMN order_items.shipping_limit_date IS 'Seller shipping deadline to hand to carrier';
COMMENT ON COLUMN order_items.price IS 'Item price in BRL';
COMMENT ON COLUMN order_items.freight_value IS 'Freight/shipping cost for this item in BRL';

-- ============================================================================
-- TABLE 8: order_payments
-- Payment details per order. An order can have multiple payment methods.
-- Composite PK (order_id, payment_sequential).
-- ============================================================================

DROP TABLE IF EXISTS order_payments CASCADE;

CREATE TABLE order_payments (
    order_id            VARCHAR(32)     NOT NULL,
    payment_sequential  SMALLINT        NOT NULL,
    payment_type        VARCHAR(20)     NOT NULL,
    payment_installments SMALLINT       NOT NULL,
    payment_value       NUMERIC(10,2)   NOT NULL,

    PRIMARY KEY (order_id, payment_sequential)
);

COMMENT ON TABLE order_payments IS 'Payment records — an order may have multiple payment methods';
COMMENT ON COLUMN order_payments.order_id IS 'FK to orders table (part of composite PK)';
COMMENT ON COLUMN order_payments.payment_sequential IS 'Payment sequence number within the order';
COMMENT ON COLUMN order_payments.payment_type IS 'Payment method: credit_card, boleto, voucher, debit_card';
COMMENT ON COLUMN order_payments.payment_installments IS 'Number of installments chosen by customer';
COMMENT ON COLUMN order_payments.payment_value IS 'Total payment value for this transaction in BRL';

-- ============================================================================
-- TABLE 9: order_reviews
-- Customer reviews for orders. One review per order (typically).
-- ============================================================================

DROP TABLE IF EXISTS order_reviews CASCADE;

CREATE TABLE order_reviews (
    review_id                   VARCHAR(32)     NOT NULL,
    order_id                    VARCHAR(32)     NOT NULL,
    review_score                SMALLINT        NOT NULL,
    review_comment_title        TEXT,
    review_comment_message      TEXT,
    review_creation_date        TIMESTAMP       NOT NULL,
    review_answer_timestamp     TIMESTAMP       NOT NULL,

    PRIMARY KEY (review_id, order_id)
);

COMMENT ON TABLE order_reviews IS 'Customer reviews and ratings for completed orders';
COMMENT ON COLUMN order_reviews.review_id IS 'Unique review identifier (PK)';
COMMENT ON COLUMN order_reviews.order_id IS 'FK to orders table';
COMMENT ON COLUMN order_reviews.review_score IS 'Rating from 1 (worst) to 5 (best)';
COMMENT ON COLUMN order_reviews.review_comment_title IS 'Optional review title';
COMMENT ON COLUMN order_reviews.review_comment_message IS 'Optional review comment body';
COMMENT ON COLUMN order_reviews.review_creation_date IS 'Date when review form was sent to customer';
COMMENT ON COLUMN order_reviews.review_answer_timestamp IS 'Timestamp when customer submitted the review';

-- ============================================================================
-- Verify all tables were created
-- ============================================================================

-- SELECT table_name 
-- FROM information_schema.tables 
-- WHERE table_schema = 'ecommerce' 
-- ORDER BY table_name;
