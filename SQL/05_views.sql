-- ============================================================================
-- File: 05_views.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Creates analytical views for common business queries.
--              Views encapsulate complex joins and aggregations for reuse.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- VIEW 1: v_order_summary
-- Purpose: Complete order overview with customer info, totals, and item count.
-- Use case: Dashboard overview, customer service lookup.
-- ============================================================================

DROP VIEW IF EXISTS v_order_summary CASCADE;

CREATE VIEW v_order_summary AS
SELECT
    o.order_id,
    o.order_status,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    c.customer_unique_id,
    c.customer_city,
    c.customer_state,
    COUNT(oi.order_item_id)                         AS total_items,
    SUM(oi.price)                                   AS total_product_value,
    SUM(oi.freight_value)                            AS total_freight,
    SUM(oi.price) + SUM(oi.freight_value)            AS total_order_value,
    -- Delivery performance: negative = early, positive = late
    EXTRACT(DAY FROM (
        o.order_delivered_customer_date - o.order_estimated_delivery_date
    ))                                               AS delivery_delay_days
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    LEFT JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY
    o.order_id,
    o.order_status,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    c.customer_unique_id,
    c.customer_city,
    c.customer_state;

COMMENT ON VIEW v_order_summary IS 'Denormalized order summary with customer info, item counts, and delivery performance';

-- ============================================================================
-- VIEW 2: v_seller_performance
-- Purpose: Aggregated seller metrics for marketplace performance evaluation.
-- Use case: Seller ranking, quality monitoring.
-- ============================================================================

DROP VIEW IF EXISTS v_seller_performance CASCADE;

CREATE VIEW v_seller_performance AS
SELECT
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id)                      AS total_orders,
    COUNT(oi.order_item_id)                          AS total_items_sold,
    ROUND(SUM(oi.price)::NUMERIC, 2)                 AS total_revenue,
    ROUND(AVG(oi.price)::NUMERIC, 2)                 AS avg_item_price,
    ROUND(AVG(r.review_score)::NUMERIC, 2)           AS avg_review_score,
    COUNT(DISTINCT oi.product_id)                     AS unique_products,
    -- Calculate average delivery time for this seller's orders
    ROUND(AVG(
        EXTRACT(DAY FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        ))
    )::NUMERIC, 1)                                    AS avg_delivery_days
FROM sellers s
    INNER JOIN order_items oi ON s.seller_id = oi.seller_id
    INNER JOIN orders o ON oi.order_id = o.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY s.seller_id, s.seller_city, s.seller_state;

COMMENT ON VIEW v_seller_performance IS 'Seller-level KPIs: revenue, volume, review scores, and delivery speed';

-- ============================================================================
-- VIEW 3: v_monthly_revenue
-- Purpose: Time-series revenue aggregation by month.
-- Use case: Trend analysis, financial reporting, dashboards.
-- ============================================================================

DROP VIEW IF EXISTS v_monthly_revenue CASCADE;

CREATE VIEW v_monthly_revenue AS
SELECT
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE   AS revenue_month,
    COUNT(DISTINCT o.order_id)                               AS total_orders,
    COUNT(oi.order_item_id)                                  AS total_items,
    ROUND(SUM(oi.price)::NUMERIC, 2)                         AS product_revenue,
    ROUND(SUM(oi.freight_value)::NUMERIC, 2)                 AS freight_revenue,
    ROUND(SUM(oi.price + oi.freight_value)::NUMERIC, 2)      AS total_revenue,
    ROUND(AVG(oi.price)::NUMERIC, 2)                         AS avg_order_value,
    -- Month-over-month growth (requires window function)
    ROUND(
        (SUM(oi.price + oi.freight_value) - LAG(SUM(oi.price + oi.freight_value)) 
            OVER (ORDER BY DATE_TRUNC('month', o.order_purchase_timestamp)))
        / NULLIF(LAG(SUM(oi.price + oi.freight_value)) 
            OVER (ORDER BY DATE_TRUNC('month', o.order_purchase_timestamp)), 0)
        * 100
    , 2)                                                      AS mom_growth_pct
FROM orders o
    INNER JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
ORDER BY revenue_month;

COMMENT ON VIEW v_monthly_revenue IS 'Monthly revenue time series with MoM growth percentage';

-- ============================================================================
-- VIEW 4: v_product_sales_ranking
-- Purpose: Product-level sales metrics with ranking within category.
-- Use case: Inventory planning, category management.
-- ============================================================================

DROP VIEW IF EXISTS v_product_sales_ranking CASCADE;

CREATE VIEW v_product_sales_ranking AS
SELECT
    p.product_id,
    COALESCE(pc.category_name_english, p.product_category_name, 'Unknown') AS category,
    COUNT(oi.order_item_id)                          AS units_sold,
    ROUND(SUM(oi.price)::NUMERIC, 2)                 AS total_revenue,
    ROUND(AVG(oi.price)::NUMERIC, 2)                 AS avg_price,
    ROUND(AVG(r.review_score)::NUMERIC, 2)           AS avg_review,
    -- Rank within category by revenue
    RANK() OVER (
        PARTITION BY COALESCE(pc.category_name_english, p.product_category_name, 'Unknown')
        ORDER BY SUM(oi.price) DESC
    )                                                 AS category_revenue_rank,
    -- Rank within category by volume
    RANK() OVER (
        PARTITION BY COALESCE(pc.category_name_english, p.product_category_name, 'Unknown')
        ORDER BY COUNT(oi.order_item_id) DESC
    )                                                 AS category_volume_rank
FROM products p
    INNER JOIN order_items oi ON p.product_id = oi.product_id
    INNER JOIN orders o ON oi.order_id = o.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY p.product_id, pc.category_name_english, p.product_category_name;

COMMENT ON VIEW v_product_sales_ranking IS 'Product sales with ranking by revenue and volume within each category';

-- ============================================================================
-- VIEW 5: v_customer_lifetime_value
-- Purpose: Calculate Customer Lifetime Value (CLV) metrics.
-- Use case: Customer segmentation, marketing targeting.
-- ============================================================================

DROP VIEW IF EXISTS v_customer_lifetime_value CASCADE;

CREATE VIEW v_customer_lifetime_value AS
SELECT
    c.customer_unique_id,
    COUNT(DISTINCT o.order_id)                               AS total_orders,
    ROUND(SUM(oi.price + oi.freight_value)::NUMERIC, 2)      AS lifetime_value,
    ROUND(AVG(oi.price + oi.freight_value)::NUMERIC, 2)      AS avg_order_value,
    MIN(o.order_purchase_timestamp)                           AS first_order_date,
    MAX(o.order_purchase_timestamp)                           AS last_order_date,
    -- Customer tenure in days
    EXTRACT(DAY FROM (
        MAX(o.order_purchase_timestamp) - MIN(o.order_purchase_timestamp)
    ))                                                        AS tenure_days,
    -- Average review score given by this customer
    ROUND(AVG(r.review_score)::NUMERIC, 2)                   AS avg_review_score,
    -- Classify customer by spending tier
    CASE 
        WHEN SUM(oi.price + oi.freight_value) >= 1000 THEN 'Platinum'
        WHEN SUM(oi.price + oi.freight_value) >= 500  THEN 'Gold'
        WHEN SUM(oi.price + oi.freight_value) >= 200  THEN 'Silver'
        ELSE 'Bronze'
    END                                                       AS customer_tier
FROM customers c
    INNER JOIN orders o ON c.customer_id = o.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY c.customer_unique_id;

COMMENT ON VIEW v_customer_lifetime_value IS 'Customer lifetime value with tier classification and purchase history';

-- ============================================================================
-- VIEW 6: v_delivery_performance
-- Purpose: Analyze on-time vs. late deliveries by state and month.
-- Use case: Logistics optimization, SLA monitoring.
-- ============================================================================

DROP VIEW IF EXISTS v_delivery_performance CASCADE;

CREATE VIEW v_delivery_performance AS
SELECT
    c.customer_state,
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE   AS order_month,
    COUNT(*)                                                 AS total_delivered,
    -- On-time: delivered on or before estimated date
    COUNT(*) FILTER (WHERE 
        o.order_delivered_customer_date <= o.order_estimated_delivery_date
    )                                                        AS on_time_count,
    -- Late: delivered after estimated date
    COUNT(*) FILTER (WHERE 
        o.order_delivered_customer_date > o.order_estimated_delivery_date
    )                                                        AS late_count,
    -- On-time percentage
    ROUND(
        COUNT(*) FILTER (WHERE 
            o.order_delivered_customer_date <= o.order_estimated_delivery_date
        )::NUMERIC / NULLIF(COUNT(*), 0) * 100
    , 2)                                                     AS on_time_pct,
    -- Average delivery time in days
    ROUND(AVG(
        EXTRACT(DAY FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        ))
    )::NUMERIC, 1)                                           AS avg_delivery_days,
    -- Average delay in days (only for late deliveries)
    ROUND(AVG(
        EXTRACT(DAY FROM (
            o.order_delivered_customer_date - o.order_estimated_delivery_date
        ))
    ) FILTER (WHERE 
        o.order_delivered_customer_date > o.order_estimated_delivery_date
    )::NUMERIC, 1)                                           AS avg_late_days
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
    AND o.order_delivered_customer_date IS NOT NULL
    AND o.order_estimated_delivery_date IS NOT NULL
GROUP BY c.customer_state, DATE_TRUNC('month', o.order_purchase_timestamp)
ORDER BY c.customer_state, order_month;

COMMENT ON VIEW v_delivery_performance IS 'Delivery SLA tracking: on-time rates and delays by state and month';

-- ============================================================================
-- Verify all views
-- ============================================================================

-- SELECT table_name AS view_name
-- FROM information_schema.views
-- WHERE table_schema = 'ecommerce'
-- ORDER BY table_name;
