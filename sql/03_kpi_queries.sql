-- =============================================================================
-- retail-sql-analytics | KPI Queries
-- Base KPIs with business interpretation comments
-- =============================================================================

SET search_path TO retail;

-- =============================================================================
-- KPI 1: Total Revenue
-- Business: Total sales before returns; primary top-line metric
-- =============================================================================

SELECT
    SUM(sales) AS total_revenue
FROM retail.fact_orders;

-- Business interpretation: Total revenue indicates overall business scale.
-- Compare YoY for growth trajectory.


-- =============================================================================
-- KPI 2: Total Profit
-- Business: Net profit across all order lines
-- =============================================================================

SELECT
    SUM(profit) AS total_profit
FROM retail.fact_orders;

-- Business interpretation: Profit drives sustainability.
-- Negative profit on some lines may indicate discount abuse or cost issues.


-- =============================================================================
-- KPI 3: Margin %
-- Business: Profit as percentage of revenue; efficiency metric
-- =============================================================================

SELECT
    SUM(sales) AS total_revenue,
    SUM(profit) AS total_profit,
    ROUND(100.0 * SUM(profit) / NULLIF(SUM(sales), 0), 2) AS margin_pct
FROM retail.fact_orders;

-- Business interpretation: Target typically 5–15% for retail.
-- Low margin may signal heavy discounting or unprofitable categories.


-- =============================================================================
-- KPI 4: Orders (distinct order count)
-- Business: Transaction volume
-- =============================================================================

SELECT
    COUNT(DISTINCT order_id) AS total_orders
FROM retail.fact_orders;

-- Business interpretation: Order count reflects demand and operational load.


-- =============================================================================
-- KPI 5: Customers (distinct customer count)
-- Business: Customer base size
-- =============================================================================

SELECT
    COUNT(DISTINCT customer_sk) AS total_customers
FROM retail.fact_orders;

-- Business interpretation: Customer count vs orders indicates repeat behavior.


-- =============================================================================
-- KPI 6: AOV (Average Order Value)
-- Business: Revenue per order; basket size indicator
-- =============================================================================

SELECT
    SUM(sales) AS total_revenue,
    COUNT(DISTINCT order_id) AS total_orders,
    ROUND(SUM(sales) / NULLIF(COUNT(DISTINCT order_id), 0), 2) AS aov
FROM retail.fact_orders;

-- Business interpretation: Higher AOV often correlates with better margins.
-- Use for upsell/cross-sell targeting.


-- =============================================================================
-- KPI 7: Revenue by Month
-- Business: Monthly trend for planning and seasonality
-- =============================================================================

SELECT
    d.year,
    d.month,
    d.month_name,
    SUM(f.sales) AS revenue,
    COUNT(DISTINCT f.order_id) AS orders
FROM retail.fact_orders f
JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
GROUP BY d.year, d.month, d.month_name
ORDER BY d.year, d.month;

-- Business interpretation: Identify seasonal peaks and troughs.
-- YoY comparison reveals growth or decline.


-- =============================================================================
-- KPI 8: Profit by Region and Category
-- Business: Geographic and category profitability
-- =============================================================================

SELECT
    g.region,
    p.category,
    SUM(f.sales) AS revenue,
    SUM(f.profit) AS profit,
    ROUND(100.0 * SUM(f.profit) / NULLIF(SUM(f.sales), 0), 2) AS margin_pct
FROM retail.fact_orders f
JOIN retail.dim_geo g ON f.geo_sk = g.geo_sk
JOIN retail.dim_product p ON f.product_sk = p.product_sk
GROUP BY g.region, p.category
ORDER BY g.region, profit DESC;

-- Business interpretation: Focus investment on high-margin region/category combos.
-- Negative profit regions need cost or pricing review.


-- =============================================================================
-- KPI 9: Return Rate (% of orders returned)
-- Business: When staging_returns is populated (Excel has Returns sheet)
-- =============================================================================

SELECT
    COUNT(DISTINCT f.order_id) AS total_orders,
    COUNT(DISTINCT CASE
        WHEN r.order_id IS NOT NULL
         AND (r.returned IS NULL OR LOWER(TRIM(r.returned)) = 'yes')
        THEN f.order_id
    END) AS returned_orders,
    ROUND(100.0 * COUNT(DISTINCT CASE
        WHEN r.order_id IS NOT NULL
         AND (r.returned IS NULL OR LOWER(TRIM(r.returned)) = 'yes')
        THEN f.order_id
    END) / NULLIF(COUNT(DISTINCT f.order_id), 0), 2) AS return_rate_pct
FROM retail.fact_orders f
LEFT JOIN retail.staging_returns r ON f.order_id = TRIM(r.order_id);

-- Business interpretation: High return rate may indicate product quality or fulfillment issues.
-- If staging_returns is empty, returned_orders = 0 and return_rate_pct = 0.


-- =============================================================================
-- KPI 10: Consolidated Dashboard (single query)
-- Business: One-shot KPI summary for reporting
-- =============================================================================

SELECT
    SUM(f.sales) AS total_revenue,
    SUM(f.profit) AS total_profit,
    ROUND(100.0 * SUM(f.profit) / NULLIF(SUM(f.sales), 0), 2) AS margin_pct,
    COUNT(DISTINCT f.order_id) AS total_orders,
    COUNT(DISTINCT f.customer_sk) AS total_customers,
    ROUND(SUM(f.sales) / NULLIF(COUNT(DISTINCT f.order_id), 0), 2) AS aov
FROM retail.fact_orders f;

-- Business interpretation: Use for executive dashboards and trend comparison.
