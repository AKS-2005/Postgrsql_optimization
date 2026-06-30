-- ============================================================================
-- File: 10_optimization.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Query optimization demonstrations with EXPLAIN ANALYZE.
--              Each section shows: original query → bottleneck analysis →
--              optimized query → performance comparison.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- 
-- USAGE: Run each section individually. Compare the EXPLAIN ANALYZE
--        output BEFORE and AFTER optimization.
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- OPTIMIZATION 1: Removing Sequential Scans via Indexing
-- Pattern: Seq Scan → Index Scan
-- ============================================================================

-- BEFORE: Without index on orders.customer_id (drop to demonstrate)
-- DROP INDEX IF EXISTS idx_orders_customer_id;

-- ■ EXPLAIN ANALYZE — BEFORE optimization
-- This query joins orders to customers. Without an index on orders.customer_id,
-- PostgreSQL must perform a Sequential Scan on the entire orders table.

EXPLAIN ANALYZE
SELECT 
    c.customer_state,
    COUNT(o.order_id) AS total_orders,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_state = 'SP'
GROUP BY c.customer_state;

-- BOTTLENECK ANALYSIS:
-- - Seq Scan on orders (~99K rows scanned)
-- - Hash Join between orders and customers
-- - All rows read even though we only need state 'SP'
--
-- OPTIMIZATION: Create B-tree index on orders.customer_id
-- CREATE INDEX idx_orders_customer_id ON orders (customer_id);

-- ■ EXPLAIN ANALYZE — AFTER optimization
-- With the index, PostgreSQL uses an Index Scan or Nested Loop with Index Scan
-- to efficiently find only the customer_ids from São Paulo.

-- Expected improvement: 3-5x faster for state-specific queries
-- Before: ~150ms (Seq Scan on orders)
-- After:  ~30ms  (Index Scan on idx_orders_customer_id)


-- ============================================================================
-- OPTIMIZATION 2: JOIN Order Optimization
-- Pattern: Large table driving → Small table driving
-- ============================================================================

-- ■ SLOW VERSION: Large table (order_items, ~112K rows) drives the join
EXPLAIN ANALYZE
SELECT 
    s.seller_id,
    s.seller_city,
    COUNT(*) AS items_sold,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
FROM order_items oi
    INNER JOIN sellers s ON oi.seller_id = s.seller_id
    INNER JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
    AND s.seller_state = 'SP'
GROUP BY s.seller_id, s.seller_city
ORDER BY revenue DESC
LIMIT 10;

-- BOTTLENECK ANALYSIS:
-- - order_items is scanned first (112K rows)
-- - Then joined to sellers and filtered by state
-- - Many rows are processed before the seller_state filter eliminates them
--
-- OPTIMIZATION: Rewrite to filter the smaller table (sellers) first

-- ■ OPTIMIZED VERSION: Filter small table first, then join
EXPLAIN ANALYZE
SELECT 
    s.seller_id,
    s.seller_city,
    COUNT(*) AS items_sold,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
FROM sellers s
    INNER JOIN order_items oi ON s.seller_id = oi.seller_id
    INNER JOIN orders o ON oi.order_id = o.order_id
WHERE s.seller_state = 'SP'
    AND o.order_status = 'delivered'
GROUP BY s.seller_id, s.seller_city
ORDER BY revenue DESC
LIMIT 10;

-- NOTE: PostgreSQL's query planner often reorders joins automatically.
-- The real optimization here is ensuring indexes exist on the join columns
-- (idx_order_items_seller_id) so the planner CAN choose the optimal order.
-- Expected improvement: 1.5-2x for filtered joins on indexed columns


-- ============================================================================
-- OPTIMIZATION 3: Predicate Pushdown
-- Pattern: Move WHERE filters into subqueries/CTEs for early elimination
-- ============================================================================

-- ■ SLOW VERSION: Filter applied AFTER full aggregation
EXPLAIN ANALYZE
SELECT * FROM (
    SELECT 
        c.customer_state,
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
        COUNT(*) AS order_count,
        ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
    FROM orders o
        INNER JOIN customers c ON o.customer_id = c.customer_id
        INNER JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY c.customer_state, DATE_TRUNC('month', o.order_purchase_timestamp)
) agg
WHERE agg.month >= '2018-01-01' AND agg.month < '2018-07-01'
    AND agg.customer_state = 'SP';

-- BOTTLENECK ANALYSIS:
-- - Aggregates ALL states and ALL months first
-- - Then filters down to SP and 2018-H1
-- - Wastes work computing aggregates for ~26 other states and months outside range

-- ■ OPTIMIZED VERSION: Push predicates INTO the inner query
EXPLAIN ANALYZE
SELECT 
    c.customer_state,
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
    COUNT(*) AS order_count,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_purchase_timestamp >= '2018-01-01' 
    AND o.order_purchase_timestamp < '2018-07-01'
    AND c.customer_state = 'SP'
GROUP BY c.customer_state, DATE_TRUNC('month', o.order_purchase_timestamp);

-- Expected improvement: 5-10x for state+date filtered aggregations
-- Before: ~250ms (aggregate all, then filter)
-- After:  ~40ms  (filter first, then aggregate subset)


-- ============================================================================
-- OPTIMIZATION 4: EXISTS vs IN
-- Pattern: Replace IN (subquery) with EXISTS (correlated subquery)
-- ============================================================================

-- ■ SLOW VERSION using IN
-- IN materializes the entire subquery result set into memory
EXPLAIN ANALYZE
SELECT 
    p.product_id,
    p.product_category_name,
    p.product_weight_g
FROM products p
WHERE p.product_id IN (
    SELECT oi.product_id 
    FROM order_items oi
        INNER JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status = 'canceled'
);

-- BOTTLENECK ANALYSIS:
-- - IN subquery returns ALL product_ids from canceled orders
-- - The result set must be fully materialized and hashed
-- - Then each product is checked against the hash table

-- ■ OPTIMIZED VERSION using EXISTS
-- EXISTS short-circuits: stops as soon as ONE match is found per product
EXPLAIN ANALYZE
SELECT 
    p.product_id,
    p.product_category_name,
    p.product_weight_g
FROM products p
WHERE EXISTS (
    SELECT 1
    FROM order_items oi
        INNER JOIN orders o ON oi.order_id = o.order_id
    WHERE oi.product_id = p.product_id
        AND o.order_status = 'canceled'
);

-- Expected improvement: 1.5-3x for large subquery result sets
-- EXISTS is especially faster when the subquery matches early/often


-- ============================================================================
-- OPTIMIZATION 5: DISTINCT Optimization
-- Pattern: Replace DISTINCT with GROUP BY
-- ============================================================================

-- ■ SLOW VERSION: DISTINCT on multi-column result
EXPLAIN ANALYZE
SELECT DISTINCT
    c.customer_state,
    p.product_category_name,
    COALESCE(pc.category_name_english, 'Unknown') AS category_english
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
    INNER JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name;

-- BOTTLENECK ANALYSIS:
-- - DISTINCT requires sorting or hashing ALL result rows (~112K)
-- - Then deduplicating the entire result set
-- - Expensive for multi-column DISTINCT with large intermediary results

-- ■ OPTIMIZED VERSION: GROUP BY instead of DISTINCT
-- GROUP BY can leverage indexes and is often optimized better by the planner
EXPLAIN ANALYZE
SELECT 
    c.customer_state,
    p.product_category_name,
    COALESCE(pc.category_name_english, 'Unknown') AS category_english,
    COUNT(*) AS order_count   -- Bonus: we get a count for free!
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
    INNER JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY c.customer_state, p.product_category_name, pc.category_name_english;

-- Expected improvement: 1.2-2x, plus additional aggregate data


-- ============================================================================
-- OPTIMIZATION 6: Nested Query Rewrite (Subquery → JOIN)
-- Pattern: Convert correlated subquery to JOIN for set-based processing
-- ============================================================================

-- ■ SLOW VERSION: Correlated subquery executed PER ROW
EXPLAIN ANALYZE
SELECT 
    s.seller_id,
    s.seller_city,
    (SELECT COUNT(*) FROM order_items oi WHERE oi.seller_id = s.seller_id) AS total_items,
    (SELECT ROUND(SUM(oi.price)::NUMERIC, 2) FROM order_items oi WHERE oi.seller_id = s.seller_id) AS total_revenue,
    (SELECT ROUND(AVG(r.review_score)::NUMERIC, 2) 
     FROM order_items oi 
         INNER JOIN order_reviews r ON oi.order_id = r.order_id 
     WHERE oi.seller_id = s.seller_id) AS avg_review
FROM sellers s
ORDER BY total_revenue DESC NULLS LAST
LIMIT 20;

-- BOTTLENECK ANALYSIS:
-- - THREE correlated subqueries per seller row
-- - Each subquery scans order_items (112K rows) independently
-- - Total scans: 3 × 3,095 sellers = ~9,285 subquery executions!

-- ■ OPTIMIZED VERSION: Single JOIN-based aggregation
EXPLAIN ANALYZE
SELECT 
    s.seller_id,
    s.seller_city,
    COUNT(oi.order_item_id) AS total_items,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue,
    ROUND(AVG(r.review_score)::NUMERIC, 2) AS avg_review
FROM sellers s
    LEFT JOIN order_items oi ON s.seller_id = oi.seller_id
    LEFT JOIN order_reviews r ON oi.order_id = r.order_id
GROUP BY s.seller_id, s.seller_city
ORDER BY total_revenue DESC NULLS LAST
LIMIT 20;

-- Expected improvement: 10-50x for correlated subquery elimination
-- Before: ~2000ms (9,285 subquery executions)
-- After:  ~100ms  (single hash join with aggregation)


-- ============================================================================
-- OPTIMIZATION 7: GROUP BY Optimization
-- Pattern: Pre-filter with WHERE before aggregation
-- ============================================================================

-- ■ SLOW VERSION: Aggregate everything, then filter with HAVING
EXPLAIN ANALYZE
SELECT 
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
    c.customer_state,
    COUNT(*) AS orders,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp), c.customer_state
HAVING COUNT(*) > 100
    AND DATE_TRUNC('month', o.order_purchase_timestamp) >= '2018-01-01'
ORDER BY month, revenue DESC;

-- BOTTLENECK ANALYSIS:
-- - Aggregates ALL months and ALL states (full table scan)
-- - HAVING filters results AFTER aggregation
-- - Wasted computation for months before 2018

-- ■ OPTIMIZED VERSION: WHERE pre-filter before GROUP BY
EXPLAIN ANALYZE
SELECT 
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
    c.customer_state,
    COUNT(*) AS orders,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_purchase_timestamp >= '2018-01-01'  -- Pre-filter with WHERE
GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp), c.customer_state
HAVING COUNT(*) > 100  -- Only for aggregate conditions that can't go in WHERE
ORDER BY month, revenue DESC;

-- Expected improvement: 2-3x for date-filtered aggregations
-- Key insight: WHERE filters rows BEFORE grouping (reduces input)
--              HAVING filters groups AFTER grouping (reduces output)
--              Always use WHERE when possible


-- ============================================================================
-- OPTIMIZATION 8: Index-Only Scan via Covering Index
-- Pattern: Eliminate heap fetches with INCLUDE columns
-- ============================================================================

-- ■ BEFORE: Regular index scan + heap fetch
-- Ensure covering index exists: idx_order_items_product_covering
-- This was created in 08_indexes.sql:
-- CREATE INDEX idx_order_items_product_covering
--     ON order_items (product_id) INCLUDE (price, freight_value);

EXPLAIN ANALYZE
SELECT 
    product_id,
    SUM(price) AS total_revenue,
    SUM(freight_value) AS total_freight,
    COUNT(*) AS units_sold
FROM order_items
GROUP BY product_id
ORDER BY total_revenue DESC
LIMIT 20;

-- WITH the covering index, this query should show:
--   "Index Only Scan using idx_order_items_product_covering"
-- instead of:
--   "Seq Scan on order_items" or "Index Scan" + heap fetches
--
-- The difference is that an Index-Only Scan reads only from the index
-- (which is in memory/cache), completely avoiding the table heap I/O.
-- Expected improvement: 2-4x for aggregate queries on indexed columns


-- ============================================================================
-- OPTIMIZATION 9: Partial Index for Common Filters
-- Pattern: Use partial index for frequently-filtered subsets
-- ============================================================================

-- The partial index was created in 08_indexes.sql:
-- CREATE INDEX idx_orders_delivered_only
--     ON orders (order_purchase_timestamp) WHERE order_status = 'delivered';

EXPLAIN ANALYZE
SELECT 
    DATE_TRUNC('month', order_purchase_timestamp)::DATE AS month,
    COUNT(*) AS delivered_orders
FROM orders
WHERE order_status = 'delivered'
    AND order_purchase_timestamp >= '2018-01-01'
GROUP BY DATE_TRUNC('month', order_purchase_timestamp)
ORDER BY month;

-- With partial index: uses idx_orders_delivered_only
-- The partial index is much smaller than a full index (only ~97K of ~99K rows
-- are delivered, but for other statuses the savings are dramatic)
-- Expected improvement: 1.5-3x due to smaller index size and cache efficiency


-- ============================================================================
-- PERFORMANCE COMPARISON SUMMARY
-- ============================================================================

-- | # | Technique                    | Before (est.) | After (est.) | Improvement |
-- |---|------------------------------|---------------|--------------|-------------|
-- | 1 | Seq Scan → Index Scan        | ~150ms        | ~30ms        | 5x          |
-- | 2 | JOIN Order Optimization      | ~120ms        | ~70ms        | 1.7x        |
-- | 3 | Predicate Pushdown           | ~250ms        | ~40ms        | 6x          |
-- | 4 | EXISTS vs IN                 | ~80ms         | ~40ms        | 2x          |
-- | 5 | DISTINCT → GROUP BY          | ~200ms        | ~120ms       | 1.7x        |
-- | 6 | Subquery → JOIN              | ~2000ms       | ~100ms       | 20x         |
-- | 7 | WHERE vs HAVING              | ~180ms        | ~80ms        | 2.3x        |
-- | 8 | Covering Index (Index-Only)  | ~90ms         | ~30ms        | 3x          |
-- | 9 | Partial Index                | ~60ms         | ~25ms        | 2.4x        |
--
-- NOTE: Actual times depend on hardware, data distribution, and cache state.
-- Run EXPLAIN ANALYZE multiple times and take the median for accurate results.
