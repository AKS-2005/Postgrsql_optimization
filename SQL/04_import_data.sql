-- ============================================================================
-- File: 04_import_data.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Imports CSV data into all tables using COPY command.
--              Tables are loaded in FK-dependency order.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- 
-- IMPORTANT: 
--   - The COPY command requires absolute file paths accessible by the 
--     PostgreSQL server process (not the client).
--   - If you get permission errors, move the Dataset files to C:\temp_dataset\
-- ============================================================================

SET search_path TO ecommerce, public;

-- Clean up any partial data before importing
TRUNCATE TABLE product_categories, customers, sellers, geolocation, products, orders, order_items, order_payments, order_reviews CASCADE;

-- ============================================================================
-- STEP 1: Load product_categories (no FK dependencies)
-- Source: product_category_name_translation.csv (71 rows)
-- ============================================================================

COPY product_categories(category_name, category_name_english)
FROM 'C:/temp_dataset/product_category_name_translation.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 2: Load customers (no FK dependencies)
-- Source: olist_customers_dataset.csv (~99K rows)
-- ============================================================================

COPY customers(customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state)
FROM 'C:/temp_dataset/olist_customers_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 3: Load sellers (no FK dependencies)
-- Source: olist_sellers_dataset.csv (~3K rows)
-- ============================================================================

COPY sellers(seller_id, seller_zip_code_prefix, seller_city, seller_state)
FROM 'C:/temp_dataset/olist_sellers_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 4: Load geolocation (no FK dependencies)
-- Source: olist_geolocation_dataset.csv (~1M rows)
-- ============================================================================

COPY geolocation(geolocation_zip_code_prefix, geolocation_lat, geolocation_lng, geolocation_city, geolocation_state)
FROM 'C:/temp_dataset/olist_geolocation_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 5: Load products (FK to product_categories — nullable)
-- Source: olist_products_dataset.csv (~32K rows)
-- ============================================================================

COPY products(product_id, product_category_name, product_name_length, product_description_length, product_photos_qty, product_weight_g, product_length_cm, product_height_cm, product_width_cm)
FROM 'C:/temp_dataset/olist_products_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 6: Load orders (FK to customers)
-- Source: olist_orders_dataset.csv (~99K rows)
-- ============================================================================

COPY orders(order_id, customer_id, order_status, order_purchase_timestamp, order_approved_at, order_delivered_carrier_date, order_delivered_customer_date, order_estimated_delivery_date)
FROM 'C:/temp_dataset/olist_orders_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 7: Load order_items (FK to orders, products, sellers)
-- Source: olist_order_items_dataset.csv (~112K rows)
-- ============================================================================

COPY order_items(order_id, order_item_id, product_id, seller_id, shipping_limit_date, price, freight_value)
FROM 'C:/temp_dataset/olist_order_items_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 8: Load order_payments (FK to orders)
-- Source: olist_order_payments_dataset.csv (~103K rows)
-- ============================================================================

COPY order_payments(order_id, payment_sequential, payment_type, payment_installments, payment_value)
FROM 'C:/temp_dataset/olist_order_payments_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- STEP 9: Load order_reviews (FK to orders)
-- Source: olist_order_reviews_dataset.csv (~104K rows)
-- ============================================================================

COPY order_reviews(review_id, order_id, review_score, review_comment_title, review_comment_message, review_creation_date, review_answer_timestamp)
FROM 'C:/temp_dataset/olist_order_reviews_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"',
    NULL ''
);

-- ============================================================================
-- POST-IMPORT: Run table statistics update
-- ============================================================================

ANALYZE product_categories;
ANALYZE customers;
ANALYZE sellers;
ANALYZE geolocation;
ANALYZE products;
ANALYZE orders;
ANALYZE order_items;
ANALYZE order_payments;
ANALYZE order_reviews;

-- ============================================================================
-- POST-IMPORT: Verify row counts across all tables
-- ============================================================================

SELECT 'product_categories' AS table_name, COUNT(*) AS row_count FROM product_categories
UNION ALL
SELECT 'customers', COUNT(*) FROM customers
UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL
SELECT 'geolocation', COUNT(*) FROM geolocation
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'order_payments', COUNT(*) FROM order_payments
UNION ALL
SELECT 'order_reviews', COUNT(*) FROM order_reviews
ORDER BY table_name;', COUNT(*) FROM order_payments
UNION ALL
SELECT 'order_reviews', COUNT(*) FROM order_reviews
ORDER BY table_name;
