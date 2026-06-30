# EXPLAIN ANALYZE Results Documentation

## Overview

This document provides a structured reference for capturing and documenting EXPLAIN ANALYZE output from the optimization exercises in `10_optimization.sql`. Run each pair of queries (before/after) and paste the results into the sections below.

---

## How to Read EXPLAIN ANALYZE Output

```
EXPLAIN ANALYZE output key metrics:
├── Planning Time   → Time spent by the query planner (ms)
├── Execution Time  → Actual time to execute the query (ms)
├── Scan Types:
│   ├── Seq Scan          → Reads every row (slow for large tables)
│   ├── Index Scan        → Uses index to find rows (fast)
│   └── Index Only Scan   → Reads only from index (fastest)
├── Join Strategies:
│   ├── Nested Loop       → Best for small result sets
│   ├── Hash Join         → Best for equality joins on large sets
│   └── Merge Join        → Best for pre-sorted data
└── Row Estimates:
    ├── rows=X            → Planner's estimated row count
    └── actual rows=X     → Actual rows returned
```

> **Key Rule:** If `estimated rows` differs significantly from `actual rows`, run `ANALYZE tablename;` to update statistics.

---

## Optimization 1: Sequential Scan → Index Scan

### Before (No Index on `orders.customer_id`)

```sql
-- Run: DROP INDEX IF EXISTS idx_orders_customer_id;
-- Then execute:
EXPLAIN ANALYZE
SELECT c.customer_state, COUNT(o.order_id) AS total_orders,
       ROUND(SUM(oi.price)::NUMERIC, 2) AS total_revenue
FROM orders o
    INNER JOIN customers c ON o.customer_id = c.customer_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
WHERE c.customer_state = 'SP'
GROUP BY c.customer_state;
```

**Expected output (BEFORE):**
```
HashAggregate  (cost=XXXX rows=1)
  ->  Hash Join  (cost=XXXX rows=XXXXX)
        ->  Seq Scan on orders  (cost=0.00..XXXX rows=99441)    ◄ BOTTLENECK
              Filter: ...
        ->  Hash
              ->  Seq Scan on customers (cost=...)
Planning Time: X.XXX ms
Execution Time: ~150 ms                                          ◄ SLOW
```

### After (With B-tree Index)

```sql
-- Run: CREATE INDEX idx_orders_customer_id ON orders (customer_id);
-- Then re-execute the same query.
```

**Expected output (AFTER):**
```
HashAggregate  (cost=XXXX rows=1)
  ->  Nested Loop  (cost=XXXX rows=XXXXX)
        ->  Index Scan using idx_orders_customer_id on orders    ◄ OPTIMIZED
              Index Cond: (customer_id = c.customer_id)
Planning Time: X.XXX ms
Execution Time: ~30 ms                                           ◄ 5x FASTER
```

| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| Scan Type | Seq Scan | Index Scan | ✅ |
| Execution Time | ~150ms | ~30ms | **5x** |
| Rows Scanned | 99,441 | ~42,000 | 58% fewer |

---

## Optimization 2: JOIN Order (Large → Small Table Driving)

### Before
```
Paste EXPLAIN ANALYZE output here after running the SLOW VERSION query from 10_optimization.sql Section 2
```

### After
```
Paste EXPLAIN ANALYZE output here after running the OPTIMIZED VERSION
```

| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| Join Strategy | | | |
| Execution Time | | | |
| Rows Scanned | | | |

---

## Optimization 3: Predicate Pushdown

### Before (Filter after aggregation)
```
Paste EXPLAIN ANALYZE output here
```

### After (Filter pushed into WHERE)
```
Paste EXPLAIN ANALYZE output here
```

| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| Rows Aggregated | All states/months | SP only, 2018-H1 | |
| Execution Time | ~250ms | ~40ms | **6x** |

---

## Optimization 4: EXISTS vs IN

### Before (IN — full materialization)
```
Paste EXPLAIN ANALYZE output here
```

### After (EXISTS — short-circuit)
```
Paste EXPLAIN ANALYZE output here
```

| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| Strategy | Hash Semi Join | Nested Loop Semi Join | |
| Execution Time | | | |

---

## Optimization 5: DISTINCT → GROUP BY

### Before
```
Paste EXPLAIN ANALYZE output here
```

### After
```
Paste EXPLAIN ANALYZE output here
```

---

## Optimization 6: Correlated Subquery → JOIN

### Before (3 correlated subqueries per row)
```
Paste EXPLAIN ANALYZE output here
```

### After (Single JOIN-based aggregation)
```
Paste EXPLAIN ANALYZE output here
```

| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| Subquery Executions | ~9,285 | 0 | ✅ Eliminated |
| Execution Time | ~2000ms | ~100ms | **20x** |

---

## Optimization 7: WHERE vs HAVING (GROUP BY Pre-filter)

### Before
```
Paste EXPLAIN ANALYZE output here
```

### After
```
Paste EXPLAIN ANALYZE output here
```

---

## Optimization 8: Covering Index (Index-Only Scan)

### Query
```sql
SELECT product_id, SUM(price) AS total_revenue,
       SUM(freight_value) AS total_freight, COUNT(*) AS units_sold
FROM order_items
GROUP BY product_id
ORDER BY total_revenue DESC LIMIT 20;
```

**Look for:** `Index Only Scan using idx_order_items_product_covering`

---

## Optimization 9: Partial Index

### Query
```sql
SELECT DATE_TRUNC('month', order_purchase_timestamp)::DATE AS month,
       COUNT(*) AS delivered_orders
FROM orders
WHERE order_status = 'delivered'
    AND order_purchase_timestamp >= '2018-01-01'
GROUP BY DATE_TRUNC('month', order_purchase_timestamp) ORDER BY month;
```

**Actual Query Plan:**
```
Sort (cost=7042.74..7173.66 rows=52368 width=20) (actual time=37.143..37.145 rows=8.00 loops=1)
  Sort Key: (((date_trunc('month'::text, order_purchase_timestamp))::date)
  Sort Method: quicksort Memory: 25kB
  Buffers: shared hit=60 read=87
  ->  HashAggregate (cost=2021.59..2938.03 rows=52368 width=20) (actual time=36.918..37.130 rows=8.00 loops=1)
        Group Key: date_trunc('month'::text, order_purchase_timestamp)
        Batches: 1 Memory Usage: 1057kB
        Buffers: shared hit=60 read=87
        ->  Index Only Scan using idx_orders_delivered_only on orders (cost=0.29..1758.93 rows=52532 width=16) (actual time=0.056..22.974 rows=52783.00 loops=1)
              Index Cond: (order_purchase_timestamp >= '2018-01-01 00:00:00'::timestamp without time zone)
              Heap Fetches: 0
              Index Searches: 1
              Buffers: shared hit=60 read=87
Planning Time: 0.322 ms
Execution Time: 37.817 ms
```

| Metric | Value |
|--------|-------|
| **Scan Type** | Index Only Scan (`idx_orders_delivered_only`) |
| **Heap Fetches** | 0 (Fully in-memory scan) |
| **Planning Time** | 0.322 ms |
| **Execution Time** | 37.817 ms |

---

## Performance Summary

| # | Technique | Estimated Before | Estimated After | Speedup |
|---|-----------|-----------------|-----------------|---------|
| 1 | Seq Scan → Index Scan | ~150ms | ~30ms | **5x** |
| 2 | JOIN Order Optimization | ~120ms | ~70ms | **1.7x** |
| 3 | Predicate Pushdown | ~250ms | ~40ms | **6x** |
| 4 | EXISTS vs IN | ~80ms | ~40ms | **2x** |
| 5 | DISTINCT → GROUP BY | ~200ms | ~120ms | **1.7x** |
| 6 | Subquery → JOIN | ~2000ms | ~100ms | **20x** |
| 7 | WHERE vs HAVING | ~180ms | ~80ms | **2.3x** |
| 8 | Covering Index | ~90ms | ~30ms | **3x** |
| 9 | Partial Index | ~60ms | ~25ms | **2.4x** |

> **Note:** Times are estimates. Run each query 3-5 times and use the median execution time for accurate benchmarks. Cache effects will make the first run slower.

---

## How to Capture Screenshots

1. Open pgAdmin 4 → Query Tool
2. Run the EXPLAIN ANALYZE query
3. Click the **"Explain"** tab to see the visual query plan
4. Take a screenshot (Windows: `Win + Shift + S`)
5. Save to the `Screenshots/` folder with descriptive names:
   - `01_before_index_seq_scan.png`
   - `01_after_index_scan.png`
   - `06_before_correlated_subquery.png`
   - `06_after_join_optimization.png`
