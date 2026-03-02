-- =============================================================================
-- retail-sql-analytics | Query Optimization
-- ADVANCED – Optional / Production considerations
-- EXPLAIN ANALYZE, index recommendations, query rewrites
-- Not required for core flow; demonstrates depth for production-readiness
-- =============================================================================

SET search_path TO retail;

-- =============================================================================
-- 1. EXPLAIN (ANALYZE, BUFFERS) - How to measure query performance
-- Run these to inspect execution plans (replace with your actual queries)
-- =============================================================================

-- Example: KPI dashboard query
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    SUM(f.sales) AS total_revenue,
    SUM(f.profit) AS total_profit,
    COUNT(DISTINCT f.order_id) AS orders,
    COUNT(DISTINCT f.customer_sk) AS customers
FROM retail.fact_orders f;

-- Look for: Seq Scan vs Index Scan, execution time, buffers hit/read


-- Example: Revenue by month (joins fact + dim_date)
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    d.year,
    d.month,
    SUM(f.sales) AS revenue
FROM retail.fact_orders f
JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
GROUP BY d.year, d.month
ORDER BY d.year, d.month;

-- Look for: Hash Join vs Nested Loop, Sort cost, GroupAggregate


-- Example: Filter by region (joins fact + dim_geo)
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT g.region, SUM(f.sales) AS revenue
FROM retail.fact_orders f
JOIN retail.dim_geo g ON f.geo_sk = g.geo_sk
WHERE g.region = 'West'
GROUP BY g.region;

-- Look for: Index usage on dim_geo.region, filter pushdown


-- =============================================================================
-- 2. Index Recommendations (btree)
-- Rationale: Support common filter, join, and sort patterns
-- =============================================================================

-- Already in 01_schema.sql:
-- idx_fact_orders_order_id
-- idx_fact_orders_order_date_sk
-- idx_fact_orders_customer_sk
-- idx_fact_orders_product_sk
-- idx_fact_orders_geo_sk
-- idx_fact_orders_order_date_customer

-- Additional indexes for common analytical patterns:

-- Covering index for revenue-by-date aggregations
CREATE INDEX IF NOT EXISTS idx_fact_orders_date_sales
    ON retail.fact_orders (order_date_sk) INCLUDE (sales, profit);

-- Composite for region + category analysis
CREATE INDEX IF NOT EXISTS idx_fact_orders_geo_product
    ON retail.fact_orders (geo_sk, product_sk);

-- Partial index for loss-making product analysis (profit < 0)
CREATE INDEX IF NOT EXISTS idx_fact_orders_negative_profit
    ON retail.fact_orders (product_sk) WHERE profit < 0;

COMMENT ON INDEX retail.idx_fact_orders_date_sales IS 'Supports date-range aggregations without table lookup for sales/profit';
COMMENT ON INDEX retail.idx_fact_orders_geo_product IS 'Supports region + category drill-down';
COMMENT ON INDEX retail.idx_fact_orders_negative_profit IS 'Partial index for loss-making product queries';


-- =============================================================================
-- 3. Query Rewrite - Case 1: Before vs After
-- BEFORE: Subquery in SELECT (correlated, runs per row)
-- =============================================================================

-- BEFORE (inefficient - correlated subquery)
-- SELECT
--     c.customer_id,
--     (SELECT SUM(f2.sales) FROM retail.fact_orders f2 WHERE f2.customer_sk = c.customer_sk) AS total_revenue
-- FROM retail.dim_customer c;

-- AFTER (efficient - single aggregation + join)
WITH customer_revenue AS (
    SELECT customer_sk, SUM(sales) AS total_revenue
    FROM retail.fact_orders
    GROUP BY customer_sk
)
SELECT c.customer_id, cr.total_revenue
FROM retail.dim_customer c
LEFT JOIN customer_revenue cr ON c.customer_sk = cr.customer_sk;


-- =============================================================================
-- 4. Query Rewrite - Case 2: Redundant JOIN elimination
-- BEFORE: Joining full dimension when only one column needed
-- =============================================================================

-- BEFORE: Full dim_product join for category filter
-- SELECT SUM(f.sales)
-- FROM retail.fact_orders f
-- JOIN retail.dim_product p ON f.product_sk = p.product_sk
-- WHERE p.category = 'Technology';

-- AFTER: Same join is necessary for filter, but ensure we use index on category
-- The key is having idx_dim_product_category (already in schema)
-- Alternative: Materialized view for pre-aggregated category metrics

-- Materialized view example for heavy aggregations
CREATE MATERIALIZED VIEW IF NOT EXISTS retail.mv_revenue_by_category_month AS
SELECT
    p.category,
    d.year,
    d.month,
    SUM(f.sales) AS revenue,
    SUM(f.profit) AS profit
FROM retail.fact_orders f
JOIN retail.dim_product p ON f.product_sk = p.product_sk
JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
GROUP BY p.category, d.year, d.month;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_revenue_cat_month
    ON retail.mv_revenue_by_category_month (category, year, month);

-- Refresh: REFRESH MATERIALIZED VIEW retail.mv_revenue_by_category_month;


-- =============================================================================
-- 5. VACUUM and ANALYZE (maintenance)
-- Run after bulk loads to update statistics
-- =============================================================================

-- VACUUM ANALYZE retail.fact_orders;
-- VACUUM ANALYZE retail.dim_customer;
-- VACUUM ANALYZE retail.dim_product;
-- VACUUM ANALYZE retail.dim_geo;
-- VACUUM ANALYZE retail.dim_date;

-- Uncomment and run after load_superstore.py and 02_transform.sql


-- =============================================================================
-- 6. Summary: Optimization Checklist
-- =============================================================================
-- 1. Use EXPLAIN (ANALYZE, BUFFERS) on slow queries
-- 2. Ensure indexes exist on FK columns and common filter columns
-- 3. Prefer CTEs and set-based logic over correlated subqueries
-- 4. Use materialized views for repeated heavy aggregations
-- 5. Run VACUUM ANALYZE after bulk loads
-- 6. Consider partitioning fact_orders by order_date_sk for very large datasets
