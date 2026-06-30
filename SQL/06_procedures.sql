-- ============================================================================
-- File: 06_procedures.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Stored procedures (PL/pgSQL) and helper functions for
--              business operations and reporting.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- FUNCTION 1: fn_days_between
-- Purpose: Calculate business-friendly day difference between two timestamps.
-- Returns: Integer number of days, or NULL if either input is NULL.
-- ============================================================================

DROP FUNCTION IF EXISTS fn_days_between(TIMESTAMP, TIMESTAMP);

CREATE OR REPLACE FUNCTION fn_days_between(
    p_start_date TIMESTAMP,
    p_end_date   TIMESTAMP
)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_start_date IS NULL OR p_end_date IS NULL THEN
        RETURN NULL;
    END IF;
    RETURN EXTRACT(DAY FROM (p_end_date - p_start_date))::INTEGER;
END;
$$;

COMMENT ON FUNCTION fn_days_between(TIMESTAMP, TIMESTAMP) 
    IS 'Calculates the number of days between two timestamps; returns NULL if either is NULL';

-- ============================================================================
-- FUNCTION 2: fn_get_delivery_status
-- Purpose: Classify delivery as 'On Time', 'Late', or 'Not Delivered'.
-- ============================================================================

DROP FUNCTION IF EXISTS fn_get_delivery_status(TIMESTAMP, TIMESTAMP);

CREATE OR REPLACE FUNCTION fn_get_delivery_status(
    p_delivered_date    TIMESTAMP,
    p_estimated_date    TIMESTAMP
)
RETURNS VARCHAR(20)
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_delivered_date IS NULL THEN
        RETURN 'Not Delivered';
    ELSIF p_estimated_date IS NULL THEN
        RETURN 'Unknown';
    ELSIF p_delivered_date <= p_estimated_date THEN
        RETURN 'On Time';
    ELSE
        RETURN 'Late';
    END IF;
END;
$$;

COMMENT ON FUNCTION fn_get_delivery_status(TIMESTAMP, TIMESTAMP) 
    IS 'Returns delivery status: On Time, Late, Not Delivered, or Unknown';

-- ============================================================================
-- FUNCTION 3: fn_calculate_order_revenue
-- Purpose: Calculate total revenue (price + freight) for a given order.
-- ============================================================================

DROP FUNCTION IF EXISTS fn_calculate_order_revenue(VARCHAR);

CREATE OR REPLACE FUNCTION fn_calculate_order_revenue(
    p_order_id VARCHAR(32)
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_revenue NUMERIC(12,2);
BEGIN
    SELECT COALESCE(SUM(price + freight_value), 0)
    INTO v_revenue
    FROM order_items
    WHERE order_id = p_order_id;
    
    RETURN v_revenue;
END;
$$;

COMMENT ON FUNCTION fn_calculate_order_revenue(VARCHAR) 
    IS 'Returns total revenue (price + freight) for a specific order';

-- ============================================================================
-- FUNCTION 4: fn_customer_order_count
-- Purpose: Return the number of orders placed by a customer (unique_id).
-- ============================================================================

DROP FUNCTION IF EXISTS fn_customer_order_count(VARCHAR);

CREATE OR REPLACE FUNCTION fn_customer_order_count(
    p_customer_unique_id VARCHAR(32)
)
RETURNS INTEGER
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    SELECT COUNT(DISTINCT o.order_id)
    INTO v_count
    FROM orders o
        INNER JOIN customers c ON o.customer_id = c.customer_id
    WHERE c.customer_unique_id = p_customer_unique_id;
    
    RETURN COALESCE(v_count, 0);
END;
$$;

COMMENT ON FUNCTION fn_customer_order_count(VARCHAR) 
    IS 'Returns the total number of orders for a given customer_unique_id';

-- ============================================================================
-- PROCEDURE 1: sp_generate_monthly_report
-- Purpose: Generate a revenue and order summary for a given year and month.
-- Usage: CALL sp_generate_monthly_report(2018, 1);
-- ============================================================================

DROP PROCEDURE IF EXISTS sp_generate_monthly_report(INTEGER, INTEGER);

CREATE OR REPLACE PROCEDURE sp_generate_monthly_report(
    p_year  INTEGER,
    p_month INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_orders      INTEGER;
    v_total_revenue     NUMERIC(12,2);
    v_avg_order_value   NUMERIC(10,2);
    v_total_customers   INTEGER;
    v_top_state         VARCHAR(2);
    v_avg_review        NUMERIC(3,2);
    v_on_time_pct       NUMERIC(5,2);
    v_start_date        TIMESTAMP;
    v_end_date          TIMESTAMP;
BEGIN
    -- Calculate date range
    v_start_date := MAKE_TIMESTAMP(p_year, p_month, 1, 0, 0, 0);
    v_end_date := v_start_date + INTERVAL '1 month';
    
    -- Total orders and revenue
    SELECT 
        COUNT(DISTINCT o.order_id),
        COALESCE(SUM(oi.price + oi.freight_value), 0),
        COALESCE(AVG(oi.price + oi.freight_value), 0)
    INTO v_total_orders, v_total_revenue, v_avg_order_value
    FROM orders o
        INNER JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_purchase_timestamp >= v_start_date
        AND o.order_purchase_timestamp < v_end_date;
    
    -- Unique customers
    SELECT COUNT(DISTINCT c.customer_unique_id)
    INTO v_total_customers
    FROM orders o
        INNER JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_purchase_timestamp >= v_start_date
        AND o.order_purchase_timestamp < v_end_date;
    
    -- Top state by order count
    SELECT c.customer_state
    INTO v_top_state
    FROM orders o
        INNER JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_purchase_timestamp >= v_start_date
        AND o.order_purchase_timestamp < v_end_date
    GROUP BY c.customer_state
    ORDER BY COUNT(*) DESC
    LIMIT 1;
    
    -- Average review score
    SELECT COALESCE(AVG(r.review_score), 0)
    INTO v_avg_review
    FROM orders o
        INNER JOIN order_reviews r ON o.order_id = r.order_id
    WHERE o.order_purchase_timestamp >= v_start_date
        AND o.order_purchase_timestamp < v_end_date;
    
    -- On-time delivery percentage
    SELECT COALESCE(
        COUNT(*) FILTER (WHERE o.order_delivered_customer_date <= o.order_estimated_delivery_date)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE o.order_delivered_customer_date IS NOT NULL), 0) * 100
    , 0)
    INTO v_on_time_pct
    FROM orders o
    WHERE o.order_purchase_timestamp >= v_start_date
        AND o.order_purchase_timestamp < v_end_date
        AND o.order_status = 'delivered';

    -- Output the report
    RAISE NOTICE '════════════════════════════════════════════════';
    RAISE NOTICE '  MONTHLY REPORT: % / %', TO_CHAR(v_start_date, 'Month'), p_year;
    RAISE NOTICE '════════════════════════════════════════════════';
    RAISE NOTICE '  Total Orders:        %', v_total_orders;
    RAISE NOTICE '  Total Revenue (BRL): %', TO_CHAR(v_total_revenue, 'FM999,999,990.00');
    RAISE NOTICE '  Avg Order Value:     %', TO_CHAR(v_avg_order_value, 'FM999,990.00');
    RAISE NOTICE '  Unique Customers:    %', v_total_customers;
    RAISE NOTICE '  Top State:           %', v_top_state;
    RAISE NOTICE '  Avg Review Score:    %', v_avg_review;
    RAISE NOTICE '  On-Time Delivery:    % %%', v_on_time_pct;
    RAISE NOTICE '════════════════════════════════════════════════';
END;
$$;

COMMENT ON PROCEDURE sp_generate_monthly_report(INTEGER, INTEGER) 
    IS 'Generates a formatted monthly performance report with key business metrics';

-- ============================================================================
-- PROCEDURE 2: sp_calculate_customer_segments
-- Purpose: Create/refresh a table of customer segments using RFM analysis.
--          R = Recency, F = Frequency, M = Monetary
-- Usage: CALL sp_calculate_customer_segments();
-- ============================================================================

-- Create the target table for segments
DROP TABLE IF EXISTS customer_segments;

CREATE TABLE customer_segments (
    customer_unique_id      VARCHAR(32)     PRIMARY KEY,
    recency_days            INTEGER,
    frequency               INTEGER,
    monetary_value           NUMERIC(12,2),
    recency_score            SMALLINT,
    frequency_score          SMALLINT,
    monetary_score           SMALLINT,
    rfm_segment              VARCHAR(30),
    last_updated             TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE customer_segments IS 'RFM-based customer segmentation computed by sp_calculate_customer_segments';

DROP PROCEDURE IF EXISTS sp_calculate_customer_segments();

CREATE OR REPLACE PROCEDURE sp_calculate_customer_segments()
LANGUAGE plpgsql
AS $$
BEGIN
    -- Clear existing segments
    TRUNCATE TABLE customer_segments;
    
    -- Insert fresh RFM analysis
    INSERT INTO customer_segments (
        customer_unique_id, recency_days, frequency, monetary_value,
        recency_score, frequency_score, monetary_score, rfm_segment
    )
    WITH rfm_base AS (
        SELECT
            c.customer_unique_id,
            -- Recency: days since last purchase (relative to max date in dataset)
            EXTRACT(DAY FROM (
                (SELECT MAX(order_purchase_timestamp) FROM orders) 
                - MAX(o.order_purchase_timestamp)
            ))::INTEGER AS recency_days,
            -- Frequency: number of orders
            COUNT(DISTINCT o.order_id) AS frequency,
            -- Monetary: total spending
            ROUND(SUM(oi.price + oi.freight_value)::NUMERIC, 2) AS monetary_value
        FROM customers c
            INNER JOIN orders o ON c.customer_id = o.customer_id
            INNER JOIN order_items oi ON o.order_id = oi.order_id
        GROUP BY c.customer_unique_id
    ),
    rfm_scored AS (
        SELECT
            *,
            NTILE(5) OVER (ORDER BY recency_days DESC) AS recency_score,
            NTILE(5) OVER (ORDER BY frequency ASC)     AS frequency_score,
            NTILE(5) OVER (ORDER BY monetary_value ASC) AS monetary_score
        FROM rfm_base
    )
    SELECT
        customer_unique_id,
        recency_days,
        frequency,
        monetary_value,
        recency_score,
        frequency_score,
        monetary_score,
        CASE
            WHEN recency_score >= 4 AND frequency_score >= 4 AND monetary_score >= 4 
                THEN 'Champions'
            WHEN recency_score >= 3 AND frequency_score >= 3 AND monetary_score >= 3 
                THEN 'Loyal Customers'
            WHEN recency_score >= 4 AND frequency_score <= 2 
                THEN 'New Customers'
            WHEN recency_score <= 2 AND frequency_score >= 3 AND monetary_score >= 3 
                THEN 'At Risk'
            WHEN recency_score <= 2 AND frequency_score <= 2 
                THEN 'Lost'
            ELSE 'Regular'
        END AS rfm_segment
    FROM rfm_scored;
    
    RAISE NOTICE 'Customer segmentation complete. % customers segmented.', 
        (SELECT COUNT(*) FROM customer_segments);
END;
$$;

COMMENT ON PROCEDURE sp_calculate_customer_segments() 
    IS 'Performs RFM analysis and populates customer_segments table with segment labels';

-- ============================================================================
-- PROCEDURE 3: sp_refresh_seller_stats
-- Purpose: Create/refresh a materialized stats table for seller dashboards.
-- Usage: CALL sp_refresh_seller_stats();
-- ============================================================================

DROP TABLE IF EXISTS seller_stats;

CREATE TABLE seller_stats (
    seller_id           VARCHAR(32)     PRIMARY KEY,
    seller_city         VARCHAR(100),
    seller_state        CHAR(2),
    total_orders        INTEGER         DEFAULT 0,
    total_revenue       NUMERIC(12,2)   DEFAULT 0,
    avg_review_score    NUMERIC(3,2),
    total_products      INTEGER         DEFAULT 0,
    avg_delivery_days   NUMERIC(5,1),
    last_refreshed      TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE seller_stats IS 'Pre-computed seller statistics refreshed by sp_refresh_seller_stats';

DROP PROCEDURE IF EXISTS sp_refresh_seller_stats();

CREATE OR REPLACE PROCEDURE sp_refresh_seller_stats()
LANGUAGE plpgsql
AS $$
BEGIN
    TRUNCATE TABLE seller_stats;
    
    INSERT INTO seller_stats (
        seller_id, seller_city, seller_state,
        total_orders, total_revenue, avg_review_score,
        total_products, avg_delivery_days
    )
    SELECT
        s.seller_id,
        s.seller_city,
        s.seller_state,
        COUNT(DISTINCT oi.order_id),
        ROUND(SUM(oi.price)::NUMERIC, 2),
        ROUND(AVG(r.review_score)::NUMERIC, 2),
        COUNT(DISTINCT oi.product_id),
        ROUND(AVG(EXTRACT(DAY FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )))::NUMERIC, 1)
    FROM sellers s
        INNER JOIN order_items oi ON s.seller_id = oi.seller_id
        INNER JOIN orders o ON oi.order_id = o.order_id
        LEFT JOIN order_reviews r ON o.order_id = r.order_id
    GROUP BY s.seller_id, s.seller_city, s.seller_state;
    
    RAISE NOTICE 'Seller stats refreshed. % sellers updated.', 
        (SELECT COUNT(*) FROM seller_stats);
END;
$$;

COMMENT ON PROCEDURE sp_refresh_seller_stats() 
    IS 'Refreshes the seller_stats table with current aggregated metrics';

-- ============================================================================
-- PROCEDURE 4: sp_archive_old_orders
-- Purpose: Move orders older than N months to an archive table.
--          Demonstrates transactional data archival pattern.
-- Usage: CALL sp_archive_old_orders(24);  -- Archive orders > 24 months old
-- ============================================================================

DROP TABLE IF EXISTS orders_archive;

CREATE TABLE orders_archive (
    LIKE orders INCLUDING ALL
);

COMMENT ON TABLE orders_archive IS 'Archive table for old orders moved by sp_archive_old_orders';

DROP PROCEDURE IF EXISTS sp_archive_old_orders(INTEGER);

CREATE OR REPLACE PROCEDURE sp_archive_old_orders(
    p_months_threshold INTEGER DEFAULT 24
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_cutoff_date   TIMESTAMP;
    v_archived      INTEGER;
BEGIN
    v_cutoff_date := NOW() - (p_months_threshold || ' months')::INTERVAL;
    
    -- Insert into archive
    WITH archived AS (
        INSERT INTO orders_archive
        SELECT * FROM orders
        WHERE order_purchase_timestamp < v_cutoff_date
            AND order_id NOT IN (SELECT order_id FROM orders_archive)
        RETURNING order_id
    )
    SELECT COUNT(*) INTO v_archived FROM archived;
    
    RAISE NOTICE 'Archived % orders older than % (% months threshold)', 
        v_archived, v_cutoff_date::DATE, p_months_threshold;
END;
$$;

COMMENT ON PROCEDURE sp_archive_old_orders(INTEGER) 
    IS 'Archives orders older than N months to orders_archive table';

-- ============================================================================
-- FUNCTION 5: fn_get_seller_rank
-- Purpose: Return a seller's revenue rank among all sellers.
-- ============================================================================

DROP FUNCTION IF EXISTS fn_get_seller_rank(VARCHAR);

CREATE OR REPLACE FUNCTION fn_get_seller_rank(
    p_seller_id VARCHAR(32)
)
RETURNS TABLE(
    seller_rank     BIGINT,
    total_sellers   BIGINT,
    total_revenue   NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    WITH seller_revenues AS (
        SELECT 
            oi.seller_id,
            SUM(oi.price) AS revenue
        FROM order_items oi
        GROUP BY oi.seller_id
    ),
    ranked AS (
        SELECT
            sr.seller_id,
            RANK() OVER (ORDER BY sr.revenue DESC) AS rnk,
            COUNT(*) OVER () AS total,
            sr.revenue
        FROM seller_revenues sr
    )
    SELECT r.rnk, r.total, ROUND(r.revenue::NUMERIC, 2)
    FROM ranked r
    WHERE r.seller_id = p_seller_id;
END;
$$;

COMMENT ON FUNCTION fn_get_seller_rank(VARCHAR) 
    IS 'Returns a seller''s revenue rank, total seller count, and their revenue';

-- ============================================================================
-- Example usage:
-- SELECT * FROM fn_get_seller_rank('some_seller_id');
-- CALL sp_generate_monthly_report(2018, 6);
-- CALL sp_calculate_customer_segments();
-- CALL sp_refresh_seller_stats();
-- CALL sp_archive_old_orders(24);
-- SELECT fn_get_delivery_status(
--     '2018-01-15 10:00:00'::TIMESTAMP,
--     '2018-01-20 00:00:00'::TIMESTAMP
-- );
-- ============================================================================
