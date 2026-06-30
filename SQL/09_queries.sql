-- ============================================================================
-- File: 09_queries.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: 32 SQL queries demonstrating all required SQL concepts.
--              Each query is annotated with the concept it demonstrates,
--              the business question it answers, and performance notes.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;


-- ============================================================================
-- QUERY 1: Basic SELECT
-- Concept: SELECT, column selection, LIMIT
-- Question: What are the most recent 20 delivered orders?
-- ============================================================================

SELECT 
    order_id,
    customer_id,
    order_status,
    order_purchase_timestamp,
    order_delivered_customer_date
FROM orders
WHERE order_status = 'delivered'
ORDER BY order_purchase_timestamp DESC
LIMIT 20;


-- ============================================================================
-- QUERY 2: Filtering (WHERE with multiple conditions)
-- Concept: WHERE, AND, BETWEEN, date filtering
-- Question: Find all orders placed in Q1 2018 that have been delivered.
-- ============================================================================

SELECT 
    order_id,
    order_status,
    order_purchase_timestamp,
    order_delivered_customer_date
FROM orders
WHERE order_purchase_timestamp BETWEEN '2018-01-01' AND '2018-03-31'
    AND order_status = 'delivered'
ORDER BY order_purchase_timestamp;


-- ============================================================================
-- QUERY 3: GROUP BY
-- Concept: GROUP BY, COUNT, aggregate functions
-- Question: How many orders were placed from each Brazilian state?
-- ============================================================================

SELECT 
    c.customer_state,
    COUNT(o.order_id) AS total_orders
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_state
ORDER BY total_orders DESC;


-- ============================================================================
-- QUERY 4: HAVING
-- Concept: HAVING clause to filter aggregated results
-- Question: Which states have more than 1,000 orders?
-- ============================================================================

SELECT 
    c.customer_state,
    COUNT(o.order_id) AS total_orders,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY c.customer_state
HAVING COUNT(o.order_id) > 1000
ORDER BY total_revenue DESC;


-- ============================================================================
-- QUERY 5: ORDER BY (multi-column sorting)
-- Concept: ORDER BY with multiple columns and directions
-- Question: Top 15 products by revenue, then by units sold.
-- ============================================================================

SELECT 
    oi.product_id,
    COALESCE(pc.category_name_english, 'Unknown') AS category,
    COUNT(*) AS units_sold,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue,
    ROUND(AVG(oi.price)::NUMERIC, 2) AS avg_price
FROM order_items oi
    INNER JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY oi.product_id, pc.category_name_english
ORDER BY total_revenue DESC, units_sold DESC
LIMIT 15;


-- ============================================================================
-- QUERY 6: INNER JOIN
-- Concept: INNER JOIN across 3 tables
-- Question: Show each order with customer city, state, and payment info.
-- ============================================================================

SELECT 
    o.order_id,
    c.customer_city,
    c.customer_state,
    o.order_purchase_timestamp,
    op.payment_type,
    op.payment_installments,
    op.payment_value
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_payments op ON o.order_id = op.order_id
ORDER BY o.order_purchase_timestamp DESC
LIMIT 20;


-- ============================================================================
-- QUERY 7: LEFT JOIN
-- Concept: LEFT JOIN to include records with no matches
-- Question: Find products that have NEVER been reviewed (no review).
-- ============================================================================

SELECT 
    p.product_id,
    COALESCE(pc.category_name_english, p.product_category_name) AS category,
    COUNT(oi.order_item_id) AS times_sold,
    COUNT(r.review_id) AS review_count
FROM products p
    LEFT JOIN order_items oi ON p.product_id = oi.product_id
    LEFT JOIN orders o ON oi.order_id = o.order_id
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY p.product_id, pc.category_name_english, p.product_category_name
HAVING COUNT(r.review_id) = 0 AND COUNT(oi.order_item_id) > 0
ORDER BY times_sold DESC
LIMIT 20;


-- ============================================================================
-- QUERY 8: SELF JOIN
-- Concept: Join a table to itself
-- Question: Find pairs of customers who live in the same city and state.
-- ============================================================================

SELECT 
    c1.customer_unique_id AS customer_1,
    c2.customer_unique_id AS customer_2,
    c1.customer_city,
    c1.customer_state
FROM customers c1
    INNER JOIN customers c2 
        ON c1.customer_city = c2.customer_city
        AND c1.customer_state = c2.customer_state
        AND c1.customer_unique_id < c2.customer_unique_id  -- Avoid duplicates
LIMIT 20;


-- ============================================================================
-- QUERY 9: CROSS JOIN
-- Concept: Cartesian product for all combinations
-- Question: Generate a matrix of all payment types × order statuses 
--           with their counts.
-- ============================================================================

SELECT 
    op.payment_type,
    o.order_status,
    COUNT(*) AS order_count
FROM order_payments op
    INNER JOIN orders o ON op.order_id = o.order_id
GROUP BY op.payment_type, o.order_status
ORDER BY op.payment_type, o.order_status;


-- ============================================================================
-- QUERY 10: UNION
-- Concept: Combine results from two queries with UNION
-- Question: List all unique cities from both customers and sellers.
-- ============================================================================

SELECT 
    customer_city AS city,
    customer_state AS state,
    'Customer' AS entity_type
FROM customers

UNION

SELECT 
    seller_city AS city,
    seller_state AS state,
    'Seller' AS entity_type
FROM sellers

ORDER BY state, city
LIMIT 30;


-- ============================================================================
-- QUERY 11: CASE
-- Concept: CASE expression for conditional logic
-- Question: Classify orders into value tiers (Budget, Mid, Premium, Luxury).
-- ============================================================================

SELECT 
    o.order_id,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS order_value,
    CASE
        WHEN SUM(oi.price) < 50   THEN 'Budget (< R$50)'
        WHEN SUM(oi.price) < 200  THEN 'Mid-Range (R$50-200)'
        WHEN SUM(oi.price) < 500  THEN 'Premium (R$200-500)'
        ELSE                           'Luxury (R$500+)'
    END AS value_tier,
    COUNT(oi.order_item_id) AS item_count
FROM orders o
    INNER JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY o.order_id
ORDER BY order_value DESC
LIMIT 20;


-- ============================================================================
-- QUERY 12: Subquery (Non-correlated)
-- Concept: Subquery in WHERE clause
-- Question: Find products priced above the overall average price.
-- ============================================================================

SELECT 
    p.product_id,
    COALESCE(pc.category_name_english, 'Unknown') AS category,
    ROUND(AVG(oi.price)::NUMERIC, 2) AS avg_price,
    (SELECT ROUND(AVG(price)::NUMERIC, 2) FROM order_items) AS overall_avg
FROM order_items oi
    INNER JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY p.product_id, pc.category_name_english
HAVING AVG(oi.price) > (SELECT AVG(price) FROM order_items)
ORDER BY avg_price DESC
LIMIT 15;


-- ============================================================================
-- QUERY 13: Correlated Subquery
-- Concept: Subquery that references the outer query
-- Question: Find customers who spent more than the average for their state.
-- ============================================================================

SELECT 
    c.customer_unique_id,
    c.customer_state,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS total_spent
FROM customers c
    INNER JOIN orders o ON c.customer_id = o.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY c.customer_unique_id, c.customer_state
HAVING SUM(oi.price) > (
    -- Correlated subquery: average spending PER state
    SELECT AVG(state_total)
    FROM (
        SELECT SUM(oi2.price) AS state_total
        FROM customers c2
            INNER JOIN orders o2 ON c2.customer_id = o2.customer_id
            INNER JOIN order_items oi2 ON o2.order_id = oi2.order_id
        WHERE c2.customer_state = c.customer_state
        GROUP BY c2.customer_unique_id
    ) state_avg
)
ORDER BY total_spent DESC
LIMIT 20;


-- ============================================================================
-- QUERY 14: Common Table Expression (CTE)
-- Concept: WITH clause for readable, reusable query blocks
-- Question: Calculate month-over-month revenue growth rate.
-- ============================================================================

WITH monthly_revenue AS (
    SELECT 
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
        ROUND(SUM(oi.price + oi.freight_value)::NUMERIC, 2) AS revenue
    FROM orders o
        INNER JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
),
growth AS (
    SELECT 
        month,
        revenue,
        LAG(revenue) OVER (ORDER BY month) AS prev_month_revenue,
        ROUND(
            (revenue - LAG(revenue) OVER (ORDER BY month))
            / NULLIF(LAG(revenue) OVER (ORDER BY month), 0) * 100
        , 2) AS growth_pct
    FROM monthly_revenue
)
SELECT * FROM growth
WHERE prev_month_revenue IS NOT NULL
ORDER BY month;


-- ============================================================================
-- QUERY 15: Recursive CTE
-- Concept: Recursive WITH for generating series / hierarchical data
-- Question: Generate a simulated installment payment schedule for an order.
-- ============================================================================

WITH RECURSIVE installment_schedule AS (
    SELECT 
        op.order_id,
        op.payment_type,
        op.payment_installments AS total_installments,
        1 AS installment_number,
        ROUND(op.payment_value / op.payment_installments, 2) AS installment_amount,
        ROUND(op.payment_value / op.payment_installments, 2) AS cumulative_paid,
        op.payment_value AS total_amount
    FROM order_payments op
    WHERE op.order_id = '73fc7af87114b39712e6da79b0a377eb'
        AND op.payment_type = 'credit_card'
        AND op.payment_installments > 1
    
    UNION ALL
    
    -- Recursive case: subsequent installments
    SELECT 
        order_id,
        payment_type,
        total_installments,
        installment_number + 1,
        installment_amount,
        ROUND(cumulative_paid + installment_amount, 2),
        total_amount
    FROM installment_schedule
    WHERE installment_number < total_installments
)
SELECT 
    order_id,
    installment_number,
    total_installments,
    installment_amount,
    cumulative_paid,
    total_amount,
    ROUND((cumulative_paid / total_amount) * 100, 1) AS pct_paid
FROM installment_schedule
ORDER BY installment_number;


-- ============================================================================
-- QUERY 16: ROW_NUMBER (Window Function)
-- Concept: Assign sequential numbers within partitions
-- Question: Find the most recent order for each customer.
-- ============================================================================

WITH ranked_orders AS (
    SELECT 
        c.customer_unique_id,
        o.order_id,
        o.order_purchase_timestamp,
        o.order_status,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id 
            ORDER BY o.order_purchase_timestamp DESC
        ) AS rn
    FROM orders o
        INNER JOIN customers c ON o.customer_id = c.customer_id
)
SELECT 
    customer_unique_id,
    order_id,
    order_purchase_timestamp,
    order_status
FROM ranked_orders
WHERE rn = 1
ORDER BY order_purchase_timestamp DESC
LIMIT 20;


-- ============================================================================
-- QUERY 17: RANK (Window Function)
-- Concept: RANK with gaps for tied values
-- Question: Rank products within each category by total revenue.
-- ============================================================================

SELECT 
    COALESCE(pc.category_name_english, 'Unknown') AS category,
    p.product_id,
    COUNT(*) AS units_sold,
    ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue,
    RANK() OVER (
        PARTITION BY COALESCE(pc.category_name_english, 'Unknown')
        ORDER BY SUM(oi.price) DESC
    ) AS revenue_rank
FROM order_items oi
    INNER JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY pc.category_name_english, p.product_id
ORDER BY category, revenue_rank
LIMIT 30;


-- ============================================================================
-- QUERY 18: DENSE_RANK (Window Function)
-- Concept: DENSE_RANK without gaps for tied values
-- Question: Rank sellers by total revenue with no gaps in ranking.
-- ============================================================================

WITH seller_revenue AS (
    SELECT 
        s.seller_id,
        s.seller_city,
        s.seller_state,
        ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue,
        COUNT(DISTINCT oi.order_id) AS total_orders
    FROM sellers s
        INNER JOIN order_items oi ON s.seller_id = oi.seller_id
    GROUP BY s.seller_id, s.seller_city, s.seller_state
)
SELECT 
    seller_id,
    seller_city,
    seller_state,
    total_revenue,
    total_orders,
    DENSE_RANK() OVER (ORDER BY total_revenue DESC) AS revenue_rank
FROM seller_revenue
ORDER BY revenue_rank
LIMIT 20;


-- ============================================================================
-- QUERY 19: NTILE (Window Function)
-- Concept: Divide rows into N equal buckets
-- Question: Segment customers into spending quartiles.
-- ============================================================================

WITH customer_spending AS (
    SELECT 
        c.customer_unique_id,
        c.customer_state,
        ROUND(SUM(oi.price + oi.freight_value)::NUMERIC, 2) AS total_spent
    FROM customers c
        INNER JOIN orders o ON c.customer_id = o.customer_id
        INNER JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY c.customer_unique_id, c.customer_state
)
SELECT 
    customer_unique_id,
    customer_state,
    total_spent,
    NTILE(4) OVER (ORDER BY total_spent DESC) AS spending_quartile,
    CASE NTILE(4) OVER (ORDER BY total_spent DESC)
        WHEN 1 THEN 'Top 25% — High Spenders'
        WHEN 2 THEN '25-50% — Above Average'
        WHEN 3 THEN '50-75% — Below Average'
        WHEN 4 THEN 'Bottom 25% — Low Spenders'
    END AS quartile_label
FROM customer_spending
ORDER BY total_spent DESC
LIMIT 20;


-- ============================================================================
-- QUERY 20: LAG / LEAD (Window Functions)
-- Concept: Access previous/next row values
-- Question: Show month-over-month revenue change with previous and next values.
-- ============================================================================

WITH monthly AS (
    SELECT 
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
        ROUND(SUM(oi.price)::NUMERIC, 2) AS revenue
    FROM orders o
        INNER JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
)
SELECT 
    month,
    revenue,
    LAG(revenue, 1) OVER (ORDER BY month)  AS prev_month_revenue,
    LEAD(revenue, 1) OVER (ORDER BY month) AS next_month_revenue,
    revenue - LAG(revenue, 1) OVER (ORDER BY month) AS revenue_change,
    CASE 
        WHEN LAG(revenue, 1) OVER (ORDER BY month) IS NULL THEN NULL
        WHEN revenue > LAG(revenue, 1) OVER (ORDER BY month) THEN '↑ Growth'
        WHEN revenue < LAG(revenue, 1) OVER (ORDER BY month) THEN '↓ Decline'
        ELSE '→ Flat'
    END AS trend
FROM monthly
ORDER BY month;


-- ============================================================================
-- QUERY 21: SUM OVER (Running Total)
-- Concept: Cumulative window aggregate
-- Question: Show running total of daily revenue across the dataset.
-- ============================================================================

WITH daily_revenue AS (
    SELECT 
        o.order_purchase_timestamp::DATE AS order_date,
        ROUND(SUM(oi.price + oi.freight_value)::NUMERIC, 2) AS daily_revenue
    FROM orders o
        INNER JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_purchase_timestamp >= '2018-01-01'
        AND o.order_purchase_timestamp < '2018-02-01'
    GROUP BY o.order_purchase_timestamp::DATE
)
SELECT 
    order_date,
    daily_revenue,
    SUM(daily_revenue) OVER (ORDER BY order_date) AS running_total,
    ROUND(AVG(daily_revenue) OVER (ORDER BY order_date), 2) AS cumulative_avg
FROM daily_revenue
ORDER BY order_date;


-- ============================================================================
-- QUERY 22: AVG OVER (Moving Average)
-- Concept: Window aggregate with ROWS frame
-- Question: Calculate a 7-day moving average of review scores.
-- ============================================================================

WITH daily_reviews AS (
    SELECT 
        review_creation_date::DATE AS review_date,
        ROUND(AVG(review_score)::NUMERIC, 2) AS avg_score,
        COUNT(*) AS review_count
    FROM order_reviews
    WHERE review_creation_date >= '2018-01-01'
    GROUP BY review_creation_date::DATE
)
SELECT 
    review_date,
    avg_score,
    review_count,
    ROUND(
        AVG(avg_score) OVER (
            ORDER BY review_date 
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )::NUMERIC
    , 2) AS moving_avg_7day
FROM daily_reviews
ORDER BY review_date
LIMIT 30;


-- ============================================================================
-- QUERY 23: COUNT with GROUP BY (Aggregate Function)
-- Concept: COUNT aggregate with grouping
-- Question: Distribution of orders by payment type.
-- ============================================================================

SELECT 
    payment_type,
    COUNT(*) AS payment_count,
    ROUND(COUNT(*)::NUMERIC / SUM(COUNT(*)) OVER () * 100, 2) AS pct_of_total,
    ROUND(SUM(payment_value)::NUMERIC, 2) AS total_value,
    ROUND(AVG(payment_value)::NUMERIC, 2) AS avg_value,
    ROUND(AVG(payment_installments)::NUMERIC, 1) AS avg_installments
FROM order_payments
GROUP BY payment_type
ORDER BY payment_count DESC;


-- ============================================================================
-- QUERY 24: STRING_AGG (String Function)
-- Concept: Aggregate strings with STRING_AGG
-- Question: For each order, show all product categories as a comma-separated list.
-- ============================================================================

SELECT 
    o.order_id,
    o.order_purchase_timestamp::DATE AS order_date,
    COUNT(oi.order_item_id) AS item_count,
    STRING_AGG(
        DISTINCT COALESCE(pc.category_name_english, 'Unknown'),
        ', ' ORDER BY COALESCE(pc.category_name_english, 'Unknown')
    ) AS categories
FROM orders o
    INNER JOIN order_items oi ON o.order_id = oi.order_id
    INNER JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN product_categories pc ON p.product_category_name = pc.category_name
GROUP BY o.order_id, o.order_purchase_timestamp
HAVING COUNT(oi.order_item_id) >= 3  -- Orders with 3+ items for interesting results
ORDER BY item_count DESC
LIMIT 15;


-- ============================================================================
-- QUERY 25: Date Functions
-- Concept: EXTRACT, AGE, DATE_PART for date manipulation
-- Question: Analyze delivery time distribution (approval to delivery).
-- ============================================================================

SELECT 
    o.order_id,
    o.order_purchase_timestamp,
    o.order_approved_at,
    o.order_delivered_customer_date,
    -- Time from purchase to approval (hours)
    ROUND(EXTRACT(EPOCH FROM (o.order_approved_at - o.order_purchase_timestamp)) / 3600, 1) 
        AS hours_to_approve,
    -- Time from approval to delivery (days)
    EXTRACT(DAY FROM AGE(o.order_delivered_customer_date, o.order_approved_at))
        AS days_to_deliver,
    -- Day of week the order was placed
    TO_CHAR(o.order_purchase_timestamp, 'Day') AS purchase_day,
    -- Was it delivered on time?
    CASE 
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date THEN 'On Time'
        ELSE 'Late'
    END AS delivery_status
FROM orders o
WHERE o.order_status = 'delivered'
    AND o.order_approved_at IS NOT NULL
    AND o.order_delivered_customer_date IS NOT NULL
ORDER BY days_to_deliver DESC NULLS LAST
LIMIT 20;


-- ============================================================================
-- QUERY 26: String Functions
-- Concept: UPPER, LOWER, INITCAP, LENGTH, POSITION, TRIM
-- Question: Standardize and analyze city names.
-- ============================================================================

SELECT 
    customer_city AS original_city,
    UPPER(customer_city) AS upper_city,
    INITCAP(customer_city) AS proper_city,
    LENGTH(customer_city) AS name_length,
    -- Find cities containing 'paulo'
    POSITION('paulo' IN LOWER(customer_city)) AS paulo_position,
    -- Extract state description
    CASE customer_state
        WHEN 'SP' THEN 'São Paulo'
        WHEN 'RJ' THEN 'Rio de Janeiro'
        WHEN 'MG' THEN 'Minas Gerais'
        WHEN 'BA' THEN 'Bahia'
        WHEN 'PR' THEN 'Paraná'
        ELSE customer_state
    END AS state_name,
    COUNT(*) AS customer_count
FROM customers
GROUP BY customer_city, customer_state
ORDER BY customer_count DESC
LIMIT 20;


-- ============================================================================
-- QUERY 27: EXTRACT / DATE_TRUNC (Advanced Date Functions)
-- Concept: Extract components and truncate timestamps
-- Question: What hours and days of the week have the most orders?
-- ============================================================================

SELECT 
    EXTRACT(DOW FROM order_purchase_timestamp) AS day_of_week,
    TO_CHAR(order_purchase_timestamp, 'Day') AS day_name,
    EXTRACT(HOUR FROM order_purchase_timestamp) AS hour_of_day,
    COUNT(*) AS order_count,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (order_approved_at - order_purchase_timestamp)) / 60
    )::NUMERIC, 1) AS avg_approval_minutes
FROM orders
WHERE order_approved_at IS NOT NULL
GROUP BY 
    EXTRACT(DOW FROM order_purchase_timestamp),
    TO_CHAR(order_purchase_timestamp, 'Day'),
    EXTRACT(HOUR FROM order_purchase_timestamp)
ORDER BY day_of_week, hour_of_day;


-- ============================================================================
-- QUERY 28: COALESCE / NULLIF
-- Concept: NULL handling functions
-- Question: Analyze review comments, handling NULLs gracefully.
-- ============================================================================

SELECT 
    review_score,
    COUNT(*) AS total_reviews,
    -- Count reviews WITH comments
    COUNT(review_comment_message) AS with_comment,
    -- Count reviews WITHOUT comments
    COUNT(*) - COUNT(review_comment_message) AS without_comment,
    -- Percentage with comments (use NULLIF to avoid division by zero)
    ROUND(
        COUNT(review_comment_message)::NUMERIC 
        / NULLIF(COUNT(*), 0) * 100
    , 2) AS comment_rate_pct,
    -- Average comment length (COALESCE for NULL handling)
    ROUND(AVG(LENGTH(COALESCE(review_comment_message, '')))::NUMERIC, 0) AS avg_comment_length,
    -- Sample comment (first non-null)
    LEFT(MIN(COALESCE(review_comment_message, 'No comment')), 80) AS sample_comment
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;


-- ============================================================================
-- QUERY 29: GREATEST / LEAST
-- Concept: Row-level min/max across columns
-- Question: Compare estimated vs actual delivery dates.
-- ============================================================================

SELECT 
    order_id,
    order_estimated_delivery_date::DATE AS estimated,
    order_delivered_customer_date::DATE AS actual,
    -- Earlier of the two dates
    LEAST(order_estimated_delivery_date, order_delivered_customer_date)::DATE AS earliest_date,
    -- Later of the two dates
    GREATEST(order_estimated_delivery_date, order_delivered_customer_date)::DATE AS latest_date,
    -- Difference in days
    ABS(EXTRACT(DAY FROM (
        order_delivered_customer_date - order_estimated_delivery_date
    )))::INTEGER AS days_difference,
    -- Classification
    CASE 
        WHEN order_delivered_customer_date <= order_estimated_delivery_date THEN 'Early/On-Time'
        ELSE 'Late by ' || EXTRACT(DAY FROM (
            order_delivered_customer_date - order_estimated_delivery_date
        ))::INTEGER || ' days'
    END AS status
FROM orders
WHERE order_status = 'delivered'
    AND order_delivered_customer_date IS NOT NULL
    AND order_estimated_delivery_date IS NOT NULL
ORDER BY days_difference DESC
LIMIT 20;


-- ============================================================================
-- QUERY 30: LATERAL JOIN
-- Concept: LATERAL subquery (row-by-row dependent subquery)
-- Question: Find the top 3 best-selling products in each category.
-- ============================================================================

SELECT 
    cat.category_name_english AS category,
    top_products.product_id,
    top_products.units_sold,
    top_products.total_revenue
FROM product_categories cat
    CROSS JOIN LATERAL (
        SELECT 
            oi.product_id,
            COUNT(*) AS units_sold,
            ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue
        FROM order_items oi
            INNER JOIN products p ON oi.product_id = p.product_id
        WHERE p.product_category_name = cat.category_name
        GROUP BY oi.product_id
        ORDER BY SUM(oi.price) DESC
        LIMIT 3
    ) top_products
ORDER BY category, total_revenue DESC;


-- ============================================================================
-- QUERY 31: GROUPING SETS
-- Concept: Multi-dimensional aggregation in a single query
-- Question: Revenue by state, by payment type, and grand total in one result.
-- ============================================================================

SELECT 
    COALESCE(c.customer_state, '--- ALL STATES ---') AS state,
    COALESCE(op.payment_type, '--- ALL TYPES ---') AS payment_type,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(op.payment_value)::NUMERIC, 2) AS total_revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_payments op ON o.order_id = op.order_id
GROUP BY GROUPING SETS (
    (c.customer_state, op.payment_type),   -- Revenue by state + payment type
    (c.customer_state),                     -- Subtotal by state
    (op.payment_type),                      -- Subtotal by payment type
    ()                                      -- Grand total
)
ORDER BY state, payment_type;


-- ============================================================================
-- QUERY 32: FILTER Clause (Conditional Aggregation)
-- Concept: FILTER clause for conditional aggregation (cleaner than CASE)
-- Question: In a single query, count orders by delivery status per month.
-- ============================================================================

SELECT 
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS month,
    COUNT(*) AS total_orders,
    COUNT(*) FILTER (WHERE o.order_status = 'delivered') AS delivered,
    COUNT(*) FILTER (WHERE o.order_status = 'shipped') AS shipped,
    COUNT(*) FILTER (WHERE o.order_status = 'canceled') AS canceled,
    COUNT(*) FILTER (WHERE o.order_status NOT IN ('delivered', 'shipped', 'canceled')) AS other,
    -- Delivery rate
    ROUND(
        COUNT(*) FILTER (WHERE o.order_status = 'delivered')::NUMERIC 
        / NULLIF(COUNT(*), 0) * 100
    , 2) AS delivery_rate_pct,
    -- Average review for delivered orders this month
    ROUND(AVG(r.review_score) FILTER (WHERE o.order_status = 'delivered')::NUMERIC, 2) 
        AS avg_delivered_review
FROM orders o
    LEFT JOIN order_reviews r ON o.order_id = r.order_id
GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
ORDER BY month;


-- ============================================================================
-- END OF QUERIES
-- Total: 32 queries covering all required SQL concepts
-- ============================================================================
