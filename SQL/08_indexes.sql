-- ============================================================================
-- File: 08_indexes.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Comprehensive indexing strategy demonstrating all major
--              PostgreSQL index types with performance justifications.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- INDEX STRATEGY OVERVIEW
-- 
-- This file creates indexes to optimize the most common query patterns:
--   1. FK lookups for JOINs (B-tree)
--   2. Date range filters (B-tree)
--   3. Exact equality matches (Hash)
--   4. Multi-column filters (Composite)
--   5. Filtered subsets (Partial)
--   6. Index-only scans (Covering with INCLUDE)
--   7. Expression-based filters (Functional)
--
-- Each index includes:
--   - WHY it was created (the query pattern it accelerates)
--   - WHAT type of index and why that type was chosen
--   - EXPECTED impact on query performance
-- ============================================================================


-- ============================================================================
-- 1. B-TREE INDEXES (Default — Best for range scans and equality)
-- ============================================================================

-- ---------------------------------------------------------
-- 1a. orders.customer_id
-- WHY: This is the FK column used in nearly every customer-order JOIN.
--      Without this index, joining orders to customers requires a Seq Scan
--      on the orders table (~99K rows) for every customer lookup.
-- TYPE: B-tree (default) — supports both equality and range scans.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_customer_id
    ON orders (customer_id);

COMMENT ON INDEX idx_orders_customer_id 
    IS 'B-tree on FK column — accelerates customer-order JOINs and customer lookup queries';

-- ---------------------------------------------------------
-- 1b. orders.order_purchase_timestamp
-- WHY: Time-based queries are the most common analytical pattern:
--      monthly reports, trend analysis, date range filtering.
-- TYPE: B-tree — efficient for range scans (BETWEEN, >, <).
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_purchase_timestamp
    ON orders (order_purchase_timestamp);

COMMENT ON INDEX idx_orders_purchase_timestamp 
    IS 'B-tree on timestamp — accelerates date range filters, ORDER BY, and time-series aggregations';

-- ---------------------------------------------------------
-- 1c. order_items.product_id
-- WHY: Product-level analytics require joining order_items to products.
--      This FK column is used in every product performance query.
-- TYPE: B-tree — supports equality lookups for JOIN conditions.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_items_product_id
    ON order_items (product_id);

COMMENT ON INDEX idx_order_items_product_id 
    IS 'B-tree on FK column — accelerates product-order_items JOINs for product analytics';

-- ---------------------------------------------------------
-- 1d. order_items.seller_id
-- WHY: Seller performance queries join order_items to sellers.
--      High-cardinality FK column (~3K distinct sellers across ~112K rows).
-- TYPE: B-tree — optimal for FK lookups with moderate cardinality.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_items_seller_id
    ON order_items (seller_id);

COMMENT ON INDEX idx_order_items_seller_id 
    IS 'B-tree on FK column — accelerates seller performance JOINs and aggregations';

-- ---------------------------------------------------------
-- 1e. order_reviews.order_id
-- WHY: Reviews are frequently joined back to orders for sentiment analysis.
-- TYPE: B-tree — equality lookup for JOIN condition.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_reviews_order_id
    ON order_reviews (order_id);

COMMENT ON INDEX idx_order_reviews_order_id 
    IS 'B-tree on FK column — accelerates order-review JOINs for sentiment analysis';

-- ---------------------------------------------------------
-- 1f. order_payments.order_id
-- WHY: Payment queries always filter or join by order_id.
--      Part of the composite PK, but a standalone index is useful
--      when querying payments without payment_sequential.
-- TYPE: B-tree — equality lookups.
-- NOTE: PostgreSQL may already use the PK index, but this explicit
--       single-column index can be more efficient for some query patterns.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_payments_order_id
    ON order_payments (order_id);

COMMENT ON INDEX idx_order_payments_order_id 
    IS 'B-tree on order_id — supplements composite PK for order-level payment queries';

-- ---------------------------------------------------------
-- 1g. orders.order_status
-- WHY: Filtering by status is common (e.g., WHERE order_status = 'delivered').
--      Low cardinality (~8 values) but still useful for partial index alternative.
-- TYPE: B-tree.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_status
    ON orders (order_status);

COMMENT ON INDEX idx_orders_status 
    IS 'B-tree on order_status — accelerates status-based filters and GROUP BY';

-- ---------------------------------------------------------
-- 1h. geolocation.geolocation_zip_code_prefix
-- WHY: Geolocation lookups are always by zip code prefix.
--      Table has ~1M rows — Seq Scan is very expensive without this index.
-- TYPE: B-tree — equality and prefix matching.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_geolocation_zip
    ON geolocation (geolocation_zip_code_prefix);

COMMENT ON INDEX idx_geolocation_zip 
    IS 'B-tree on zip code — critical for geo lookups on a 1M-row table';


-- ============================================================================
-- 2. HASH INDEX (Best for exact equality — no range scans)
-- ============================================================================

-- ---------------------------------------------------------
-- 2a. customers.customer_unique_id
-- WHY: Customer deduplication and CLV queries always do
--      WHERE customer_unique_id = 'xxx' (exact equality only).
--      Hash indexes are ~30% smaller than B-tree for equality-only
--      lookups and have O(1) average lookup time.
-- TYPE: Hash — optimized for equality-only lookups.
-- NOTE: Hash indexes are WAL-logged since PostgreSQL 10 and fully safe.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_customers_unique_id_hash
    ON customers USING hash (customer_unique_id);

COMMENT ON INDEX idx_customers_unique_id_hash 
    IS 'Hash index on customer_unique_id — optimized for exact equality lookups (CLV, dedup)';


-- ============================================================================
-- 3. COMPOSITE INDEX (Multi-column — for queries filtering on multiple columns)
-- ============================================================================

-- ---------------------------------------------------------
-- 3a. order_items(order_id, product_id)
-- WHY: Queries that filter or join on both order_id AND product_id
--      (e.g., "which products were in a specific order?") benefit from
--      a composite index. The leftmost column (order_id) also serves
--      standalone queries.
-- TYPE: B-tree composite — follows the left-prefix rule.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_items_order_product
    ON order_items (order_id, product_id);

COMMENT ON INDEX idx_order_items_order_product 
    IS 'Composite B-tree — optimizes queries filtering on both order_id and product_id';

-- ---------------------------------------------------------
-- 3b. orders(customer_id, order_purchase_timestamp)
-- WHY: Customer order history queries filter by customer_id and then
--      sort or filter by purchase date. The composite index enables
--      an efficient range scan within a customer's orders.
-- TYPE: B-tree composite.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_customer_timestamp
    ON orders (customer_id, order_purchase_timestamp);

COMMENT ON INDEX idx_orders_customer_timestamp 
    IS 'Composite B-tree — optimizes customer order history with date filtering';


-- ============================================================================
-- 4. PARTIAL INDEX (Only index a subset of rows — smaller, faster)
-- ============================================================================

-- ---------------------------------------------------------
-- 4a. Delivered orders only
-- WHY: ~97% of analytical queries filter for delivered orders.
--      A partial index on only delivered orders is ~3% the size
--      of a full index and faster for the common case.
-- TYPE: B-tree with WHERE clause.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_delivered_only
    ON orders (order_purchase_timestamp)
    WHERE order_status = 'delivered';

COMMENT ON INDEX idx_orders_delivered_only 
    IS 'Partial B-tree — indexes only delivered orders for faster analytical queries';

-- ---------------------------------------------------------
-- 4b. High-value order items (price > 500 BRL)
-- WHY: Queries analyzing premium products or fraud detection
--      focus on high-value items. This partial index covers ~5%
--      of order_items, dramatically reducing scan size.
-- TYPE: B-tree with WHERE clause.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_items_high_value
    ON order_items (price)
    WHERE price > 500;

COMMENT ON INDEX idx_order_items_high_value 
    IS 'Partial B-tree — indexes only high-value items (>500 BRL) for premium/fraud analysis';


-- ============================================================================
-- 5. COVERING INDEX (INCLUDE — enables Index-Only Scans)
-- ============================================================================

-- ---------------------------------------------------------
-- 5a. order_items by product_id INCLUDE (price, freight_value)
-- WHY: Product revenue queries need product_id (for filtering/joining)
--      and price + freight_value (for aggregation). Including these
--      columns in the index enables an Index-Only Scan — PostgreSQL
--      reads only the index, never touching the table heap.
-- TYPE: B-tree with INCLUDE (PostgreSQL 11+).
-- IMPACT: Eliminates heap fetches for product revenue calculations.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_order_items_product_covering
    ON order_items (product_id) INCLUDE (price, freight_value);

COMMENT ON INDEX idx_order_items_product_covering 
    IS 'Covering index (INCLUDE) — enables Index-Only Scan for product revenue aggregations';

-- ---------------------------------------------------------
-- 5b. orders by status INCLUDE (customer_id, order_purchase_timestamp)
-- WHY: Dashboard queries that group by status and need customer/date
--      can be served entirely from this covering index.
-- TYPE: B-tree with INCLUDE.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_status_covering
    ON orders (order_status) INCLUDE (customer_id, order_purchase_timestamp);

COMMENT ON INDEX idx_orders_status_covering 
    IS 'Covering index — enables Index-Only Scan for status-based dashboard queries';


-- ============================================================================
-- 6. FUNCTIONAL INDEX (Expression-based — for computed lookups)
-- ============================================================================

-- ---------------------------------------------------------
-- 6a. LOWER(customer_city)
-- WHY: City names in the dataset are inconsistent (mixed case).
--      Queries using WHERE LOWER(customer_city) = 'sao paulo'
--      cannot use a regular index on customer_city.
--      A functional index on the LOWER() expression solves this.
-- TYPE: B-tree on expression.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_customers_city_lower
    ON customers (LOWER(customer_city));

COMMENT ON INDEX idx_customers_city_lower 
    IS 'Functional B-tree on LOWER(city) — enables case-insensitive city search';

-- ---------------------------------------------------------
-- 6b. DATE_TRUNC('month', order_purchase_timestamp)
-- WHY: Monthly aggregation queries use DATE_TRUNC('month', ...) in
--      GROUP BY. Without this index, PostgreSQL must compute the
--      truncation for every row. The functional index pre-computes it.
-- TYPE: B-tree on expression.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_orders_purchase_month
    ON orders (DATE_TRUNC('month', order_purchase_timestamp));

COMMENT ON INDEX idx_orders_purchase_month 
    IS 'Functional B-tree on DATE_TRUNC — accelerates monthly aggregation GROUP BY';

-- ---------------------------------------------------------
-- 6c. LOWER(seller_city) for sellers
-- WHY: Same rationale as customer city — case-insensitive seller lookups.
-- TYPE: B-tree on expression.
-- ---------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_sellers_city_lower
    ON sellers (LOWER(seller_city));

COMMENT ON INDEX idx_sellers_city_lower 
    IS 'Functional B-tree on LOWER(city) — enables case-insensitive seller city search';


-- ============================================================================
-- INDEX SIZE ANALYSIS
-- Run after creating all indexes to see their storage impact.
-- ============================================================================

-- SELECT
--     schemaname,
--     indexname,
--     tablename,
--     pg_size_pretty(pg_relation_size(indexname::regclass)) AS index_size
-- FROM pg_indexes
-- WHERE schemaname = 'ecommerce'
-- ORDER BY pg_relation_size(indexname::regclass) DESC;

-- ============================================================================
-- INDEX USAGE VERIFICATION
-- Run after executing queries to verify indexes are being used.
-- ============================================================================

-- SELECT
--     schemaname,
--     relname AS table_name,
--     indexrelname AS index_name,
--     idx_scan AS times_used,
--     idx_tup_read AS tuples_read,
--     idx_tup_fetch AS tuples_fetched
-- FROM pg_stat_user_indexes
-- WHERE schemaname = 'ecommerce'
-- ORDER BY idx_scan DESC;
