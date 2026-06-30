-- ============================================================================
-- File: 11_monitoring.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: PostgreSQL monitoring queries using system catalog views
--              for connection management, table health, index usage,
--              and lock detection.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- 1. pg_stat_activity — Active Connections & Running Queries
-- Purpose: Monitor currently active connections, find long-running queries,
--          and identify idle connections consuming resources.
-- ============================================================================

-- 1a. View all active connections
SELECT 
    pid,
    usename AS username,
    datname AS database,
    client_addr AS client_ip,
    state,
    query_start,
    NOW() - query_start AS query_duration,
    LEFT(query, 100) AS current_query
FROM pg_stat_activity
WHERE datname = 'olist_ecommerce'
ORDER BY query_start;

-- 1b. Find long-running queries (> 5 seconds)
-- USE CASE: Identify queries that may need optimization or cancellation
SELECT 
    pid,
    usename,
    state,
    NOW() - query_start AS duration,
    LEFT(query, 200) AS query_text,
    wait_event_type,
    wait_event
FROM pg_stat_activity
WHERE datname = 'olist_ecommerce'
    AND state = 'active'
    AND NOW() - query_start > INTERVAL '5 seconds'
ORDER BY duration DESC;

-- 1c. Count connections by state
-- USE CASE: Monitor connection pool health
SELECT 
    state,
    COUNT(*) AS connection_count,
    ROUND(COUNT(*)::NUMERIC / SUM(COUNT(*)) OVER () * 100, 2) AS pct
FROM pg_stat_activity
WHERE datname = 'olist_ecommerce'
GROUP BY state
ORDER BY connection_count DESC;

-- 1d. Kill a specific long-running query (use with caution!)
-- SELECT pg_cancel_backend(<pid>);      -- Graceful cancellation
-- SELECT pg_terminate_backend(<pid>);   -- Force termination


-- ============================================================================
-- 2. pg_stat_user_tables — Table Health & Scan Statistics
-- Purpose: Monitor sequential vs index scan ratios, dead tuples,
--          and autovacuum activity for each table.
-- ============================================================================

-- 2a. Table scan statistics: Seq Scan vs Index Scan ratio
-- KEY INSIGHT: A high seq_scan count relative to idx_scan indicates
--              missing indexes. Ideally idx_scan >> seq_scan.
SELECT 
    schemaname,
    relname AS table_name,
    seq_scan,
    seq_tup_read,
    idx_scan,
    idx_tup_fetch,
    -- Index efficiency: higher is better
    CASE 
        WHEN seq_scan + idx_scan = 0 THEN 'No scans'
        ELSE ROUND(idx_scan::NUMERIC / (seq_scan + idx_scan) * 100, 2)::TEXT || '%'
    END AS index_hit_rate,
    n_live_tup AS live_rows,
    n_dead_tup AS dead_rows,
    -- Dead tuple ratio: high values indicate need for VACUUM
    CASE 
        WHEN n_live_tup = 0 THEN '0%'
        ELSE ROUND(n_dead_tup::NUMERIC / (n_live_tup + n_dead_tup) * 100, 2)::TEXT || '%'
    END AS dead_tuple_pct
FROM pg_stat_user_tables
WHERE schemaname = 'ecommerce'
ORDER BY seq_scan DESC;

-- 2b. Tables that need vacuuming (high dead tuple count)
SELECT 
    relname AS table_name,
    n_live_tup AS live_tuples,
    n_dead_tup AS dead_tuples,
    last_vacuum,
    last_autovacuum,
    last_analyze,
    last_autoanalyze
FROM pg_stat_user_tables
WHERE schemaname = 'ecommerce'
    AND n_dead_tup > 1000
ORDER BY n_dead_tup DESC;

-- 2c. Table sizes with row counts
SELECT 
    relname AS table_name,
    n_live_tup AS estimated_rows,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid)) AS table_size,
    pg_size_pretty(pg_total_relation_size(relid) - pg_relation_size(relid)) AS index_size
FROM pg_stat_user_tables
WHERE schemaname = 'ecommerce'
ORDER BY pg_total_relation_size(relid) DESC;


-- ============================================================================
-- 3. pg_stat_user_indexes — Index Usage Analysis
-- Purpose: Identify unused indexes (candidates for removal) and
--          heavily-used indexes (candidates for optimization).
-- ============================================================================

-- 3a. Index usage statistics
SELECT 
    schemaname,
    relname AS table_name,
    indexrelname AS index_name,
    idx_scan AS times_used,
    idx_tup_read AS tuples_read,
    idx_tup_fetch AS tuples_fetched,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'ecommerce'
ORDER BY idx_scan DESC;

-- 3b. Unused indexes (candidates for removal)
-- IMPORTANT: Unused indexes still consume disk space and slow down writes.
--            If an index has 0 scans since the last stats reset, consider dropping it.
SELECT 
    schemaname,
    relname AS table_name,
    indexrelname AS index_name,
    idx_scan AS times_used,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'ecommerce'
    AND idx_scan = 0
ORDER BY pg_relation_size(indexrelid) DESC;

-- 3c. Most effective indexes (high scan count, efficient tuple fetch)
SELECT 
    indexrelname AS index_name,
    relname AS table_name,
    idx_scan AS scans,
    idx_tup_read AS tuples_read,
    idx_tup_fetch AS tuples_fetched,
    CASE 
        WHEN idx_tup_read = 0 THEN 'N/A'
        ELSE ROUND(idx_tup_fetch::NUMERIC / idx_tup_read * 100, 2)::TEXT || '%'
    END AS fetch_efficiency,
    pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes
WHERE schemaname = 'ecommerce'
    AND idx_scan > 0
ORDER BY idx_scan DESC
LIMIT 15;


-- ============================================================================
-- 4. pg_indexes — Index Definitions & Metadata
-- Purpose: List all indexes with their definitions, types, and sizes.
-- ============================================================================

-- 4a. All indexes in the ecommerce schema with definitions
SELECT 
    tablename AS table_name,
    indexname AS index_name,
    indexdef AS index_definition,
    pg_size_pretty(pg_relation_size(indexname::regclass)) AS index_size
FROM pg_indexes
WHERE schemaname = 'ecommerce'
ORDER BY tablename, indexname;

-- 4b. Index count per table
SELECT 
    tablename AS table_name,
    COUNT(*) AS index_count,
    STRING_AGG(indexname, ', ' ORDER BY indexname) AS index_names
FROM pg_indexes
WHERE schemaname = 'ecommerce'
GROUP BY tablename
ORDER BY index_count DESC;

-- 4c. Total index storage used
SELECT 
    pg_size_pretty(SUM(pg_relation_size(indexname::regclass))) AS total_index_size
FROM pg_indexes
WHERE schemaname = 'ecommerce';


-- ============================================================================
-- 5. pg_locks — Lock Contention Detection
-- Purpose: Identify blocking locks that cause query waiting/deadlocks.
-- ============================================================================

-- 5a. Current locks in the database
SELECT 
    l.locktype,
    l.relation::regclass AS table_name,
    l.mode AS lock_mode,
    l.granted,
    l.pid,
    a.usename,
    a.state AS session_state,
    LEFT(a.query, 100) AS query,
    a.query_start,
    NOW() - a.query_start AS lock_duration
FROM pg_locks l
    INNER JOIN pg_stat_activity a ON l.pid = a.pid
WHERE l.database = (SELECT oid FROM pg_database WHERE datname = 'olist_ecommerce')
    AND l.relation IS NOT NULL
ORDER BY l.granted, lock_duration DESC;

-- 5b. Blocking queries — find who is blocking whom
-- This is critical for resolving production lock contention
SELECT 
    blocked.pid AS blocked_pid,
    blocked.usename AS blocked_user,
    LEFT(blocked.query, 100) AS blocked_query,
    blocking.pid AS blocking_pid,
    blocking.usename AS blocking_user,
    LEFT(blocking.query, 100) AS blocking_query,
    NOW() - blocked.query_start AS wait_duration
FROM pg_stat_activity blocked
    INNER JOIN pg_locks bl ON blocked.pid = bl.pid AND NOT bl.granted
    INNER JOIN pg_locks kl ON bl.locktype = kl.locktype
        AND bl.database IS NOT DISTINCT FROM kl.database
        AND bl.relation IS NOT DISTINCT FROM kl.relation
        AND bl.page IS NOT DISTINCT FROM kl.page
        AND bl.tuple IS NOT DISTINCT FROM kl.tuple
        AND bl.virtualxid IS NOT DISTINCT FROM kl.virtualxid
        AND bl.transactionid IS NOT DISTINCT FROM kl.transactionid
        AND bl.classid IS NOT DISTINCT FROM kl.classid
        AND bl.objid IS NOT DISTINCT FROM kl.objid
        AND bl.objsubid IS NOT DISTINCT FROM kl.objsubid
        AND bl.pid != kl.pid
        AND kl.granted
    INNER JOIN pg_stat_activity blocking ON kl.pid = blocking.pid
ORDER BY wait_duration DESC;

-- 5c. Lock type summary
SELECT 
    locktype,
    mode,
    COUNT(*) AS lock_count,
    COUNT(*) FILTER (WHERE granted) AS granted,
    COUNT(*) FILTER (WHERE NOT granted) AS waiting
FROM pg_locks
WHERE database = (SELECT oid FROM pg_database WHERE datname = 'olist_ecommerce')
GROUP BY locktype, mode
ORDER BY lock_count DESC;


-- ============================================================================
-- 6. BONUS: Database-Level Health Dashboard Query
-- Purpose: One-stop health check for the entire database.
-- ============================================================================

SELECT 
    'Database Size' AS metric,
    pg_size_pretty(pg_database_size('olist_ecommerce')) AS value
UNION ALL
SELECT 
    'Active Connections',
    COUNT(*)::TEXT
FROM pg_stat_activity
WHERE datname = 'olist_ecommerce' AND state = 'active'
UNION ALL
SELECT 
    'Idle Connections',
    COUNT(*)::TEXT
FROM pg_stat_activity
WHERE datname = 'olist_ecommerce' AND state = 'idle'
UNION ALL
SELECT 
    'Total Tables',
    COUNT(*)::TEXT
FROM pg_stat_user_tables
WHERE schemaname = 'ecommerce'
UNION ALL
SELECT 
    'Total Indexes',
    COUNT(*)::TEXT
FROM pg_indexes
WHERE schemaname = 'ecommerce'
UNION ALL
SELECT 
    'Cache Hit Ratio',
    ROUND(
        SUM(heap_blks_hit)::NUMERIC 
        / NULLIF(SUM(heap_blks_hit) + SUM(heap_blks_read), 0) * 100
    , 2)::TEXT || '%'
FROM pg_statio_user_tables
WHERE schemaname = 'ecommerce'
UNION ALL
SELECT 
    'Index Hit Ratio',
    ROUND(
        SUM(idx_blks_hit)::NUMERIC 
        / NULLIF(SUM(idx_blks_hit) + SUM(idx_blks_read), 0) * 100
    , 2)::TEXT || '%'
FROM pg_statio_user_indexes
WHERE schemaname = 'ecommerce';
