-- =============================================================================
-- retail-sql-analytics | Business Questions
-- Format: Question → SQL → Insight expected
-- 12+ retail analytics questions
-- =============================================================================

SET search_path TO retail;

-- =============================================================================
-- Q1: What is our total revenue and profit for the full period?
-- Insight: Baseline performance metrics for the business
-- =============================================================================

SELECT
    ROUND(SUM(sales), 2) AS total_revenue,
    ROUND(SUM(profit), 2) AS total_profit,
    ROUND(100.0 * SUM(profit) / NULLIF(SUM(sales), 0), 2) AS margin_pct
FROM retail.fact_orders;

-- Expected: Single row with aggregate totals. Use for executive summary.


-- =============================================================================
-- Q2: Which region generates the most profit?
-- Insight: Geographic focus for investment and resource allocation
-- =============================================================================

SELECT
    g.region,
    ROUND(SUM(f.profit), 2) AS profit,
    ROUND(SUM(f.sales), 2) AS revenue
FROM retail.fact_orders f
JOIN retail.dim_geo g ON f.geo_sk = g.geo_sk
GROUP BY g.region
ORDER BY profit DESC;

-- Expected: West and East typically lead. South may underperform.


-- =============================================================================
-- Q3: Which product category has the highest margin?
-- Insight: Category mix strategy; promote high-margin categories
-- =============================================================================

SELECT
    p.category,
    ROUND(SUM(f.sales), 2) AS revenue,
    ROUND(SUM(f.profit), 2) AS profit,
    ROUND(100.0 * SUM(f.profit) / NULLIF(SUM(f.sales), 0), 2) AS margin_pct
FROM retail.fact_orders f
JOIN retail.dim_product p ON f.product_sk = p.product_sk
GROUP BY p.category
ORDER BY margin_pct DESC;

-- Expected: Technology often has highest margin; Furniture may be lower.


-- =============================================================================
-- Q4: How many customers made repeat purchases (2+ orders)?
-- Insight: Customer loyalty and retention health
-- =============================================================================

WITH order_counts AS (
    SELECT customer_sk, COUNT(DISTINCT order_id) AS orders
    FROM retail.fact_orders
    GROUP BY customer_sk
)
SELECT
    COUNT(*) FILTER (WHERE orders >= 2) AS repeat_customers,
    COUNT(*) AS total_customers,
    ROUND(100.0 * COUNT(*) FILTER (WHERE orders >= 2) / NULLIF(COUNT(*), 0), 2) AS repeat_pct
FROM order_counts;

-- Expected: Repeat rate indicates stickiness. Target >30% for healthy retail.


-- =============================================================================
-- Q5: What is the average order value by customer segment?
-- Insight: Segment-specific pricing and promotion strategies
-- =============================================================================

SELECT
    c.segment,
    COUNT(DISTINCT f.order_id) AS orders,
    ROUND(SUM(f.sales) / NULLIF(COUNT(DISTINCT f.order_id), 0), 2) AS aov
FROM retail.fact_orders f
JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
GROUP BY c.segment
ORDER BY aov DESC;

-- Expected: Corporate often has higher AOV than Consumer.


-- =============================================================================
-- Q6: Which products are losing money (profit < 0)?
-- Insight: Candidates for price increase, cost reduction, or discontinuation
-- =============================================================================

SELECT
    p.product_id,
    p.product_name,
    p.category,
    ROUND(SUM(f.profit), 2) AS profit,
    ROUND(SUM(f.sales), 2) AS revenue
FROM retail.fact_orders f
JOIN retail.dim_product p ON f.product_sk = p.product_sk
GROUP BY p.product_id, p.product_name, p.category
HAVING SUM(f.profit) < 0
ORDER BY SUM(f.profit) ASC
LIMIT 20;

-- Expected: Binders, tables, some furniture often show losses.


-- =============================================================================
-- Q7: How does discount level affect profit margin?
-- Insight: Discount strategy; high discounts may erode margin
-- =============================================================================

WITH discount_bucket AS (
    SELECT
        CASE
            WHEN discount = 0 THEN '0%'
            WHEN discount <= 0.10 THEN '1-10%'
            WHEN discount <= 0.20 THEN '11-20%'
            WHEN discount <= 0.30 THEN '21-30%'
            ELSE '30%+'
        END AS bucket,
        sales,
        profit
    FROM retail.fact_orders
)
SELECT
    bucket,
    ROUND(SUM(sales), 2) AS revenue,
    ROUND(SUM(profit), 2) AS profit,
    ROUND(100.0 * SUM(profit) / NULLIF(SUM(sales), 0), 2) AS margin_pct
FROM discount_bucket
GROUP BY bucket
ORDER BY MIN(CASE bucket WHEN '0%' THEN 0 WHEN '1-10%' THEN 1 WHEN '11-20%' THEN 2 WHEN '21-30%' THEN 3 ELSE 4 END);

-- Expected: Higher discount buckets typically show lower or negative margin.


-- =============================================================================
-- Q8: What is month-over-month revenue growth?
-- Insight: Trend and seasonality; identify growth or decline months
-- =============================================================================

WITH monthly AS (
    SELECT
        DATE_TRUNC('month', d.full_date)::DATE AS month_start,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY DATE_TRUNC('month', d.full_date)
)
SELECT
    month_start,
    revenue,
    LAG(revenue) OVER (ORDER BY month_start) AS prev_month,
    ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month_start))
          / NULLIF(LAG(revenue) OVER (ORDER BY month_start), 0), 2) AS mom_growth_pct
FROM monthly
ORDER BY month_start;

-- Expected: Seasonal spikes (e.g. Q4); negative growth in off-peak months.


-- =============================================================================
-- Q9: Which ship mode is most profitable?
-- Insight: Logistics strategy; balance speed vs cost
-- =============================================================================

SELECT
    ship_mode,
    COUNT(DISTINCT order_id) AS orders,
    ROUND(SUM(sales), 2) AS revenue,
    ROUND(SUM(profit), 2) AS profit,
    ROUND(100.0 * SUM(profit) / NULLIF(SUM(sales), 0), 2) AS margin_pct
FROM retail.fact_orders
GROUP BY ship_mode
ORDER BY profit DESC;

-- Expected: Standard Class often has highest volume; express may have lower margin.


-- =============================================================================
-- Q10: What percentage of revenue comes from the top 10% of customers?
-- Insight: Customer concentration risk; Pareto analysis
-- =============================================================================

WITH customer_rev AS (
    SELECT
        c.customer_id,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    GROUP BY c.customer_id
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (ORDER BY revenue DESC) AS rn,
        COUNT(*) OVER () AS total_customers,
        SUM(revenue) OVER () AS total_revenue
    FROM customer_rev
),
top_10_pct AS (
    SELECT * FROM ranked
    WHERE rn <= CEIL(0.10 * total_customers)
),
totals AS (
    SELECT SUM(revenue) AS total_revenue FROM customer_rev
)
SELECT
    ROUND(100.0 * SUM(tp.revenue) / NULLIF(t.total_revenue, 0), 2) AS top_10_pct_customer_revenue_share
FROM top_10_pct tp
CROSS JOIN totals t
GROUP BY t.total_revenue;

-- Expected: Often 40-60% of revenue from top 10% of customers (Pareto).


-- =============================================================================
-- Q11: Which states have negative total profit?
-- Insight: Geographic underperformers; review pricing or costs
-- =============================================================================

SELECT
    g.state,
    g.region,
    ROUND(SUM(f.profit), 2) AS profit,
    ROUND(SUM(f.sales), 2) AS revenue
FROM retail.fact_orders f
JOIN retail.dim_geo g ON f.geo_sk = g.geo_sk
GROUP BY g.state, g.region
HAVING SUM(f.profit) < 0
ORDER BY profit ASC;

-- Expected: Some states (e.g. Texas, Ohio) may show losses in Superstore data.


-- =============================================================================
-- Q12: What is the average days between orders for repeat customers?
-- Insight: Purchase frequency; informs re-engagement campaigns
-- =============================================================================

WITH order_dates AS (
    SELECT
        f.customer_sk,
        d.full_date AS order_date,
        LAG(d.full_date) OVER (PARTITION BY f.customer_sk ORDER BY d.full_date) AS prev_date
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY f.customer_sk, d.full_date
),
gaps AS (
    SELECT (order_date - prev_date) AS days_between
    FROM order_dates
    WHERE prev_date IS NOT NULL
)
SELECT
    ROUND(AVG(days_between), 1) AS avg_days_between_orders,
    MIN(days_between) AS min_days,
    MAX(days_between) AS max_days
FROM gaps;

-- Expected: Typical range 30-90 days for repeat retail customers.


-- =============================================================================
-- Q13: Which sub-category has the most loss-making products?
-- Insight: Problem areas for product assortment review
-- =============================================================================

WITH product_profit AS (
    SELECT
        p.sub_category,
        p.product_id,
        SUM(f.profit) AS profit
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.sub_category, p.product_id
),
loss_products AS (
    SELECT sub_category, COUNT(*) AS loss_product_count
    FROM product_profit
    WHERE profit < 0
    GROUP BY sub_category
)
SELECT * FROM loss_products
ORDER BY loss_product_count DESC;

-- Expected: Binders, Tables, Bookcases often have multiple loss-making SKUs.


-- =============================================================================
-- Q14: How does revenue break down by year and quarter?
-- Insight: YoY and QoQ trends for planning
-- =============================================================================

SELECT
    d.year,
    d.quarter,
    ROUND(SUM(f.sales), 2) AS revenue,
    ROUND(SUM(f.profit), 2) AS profit,
    COUNT(DISTINCT f.order_id) AS orders
FROM retail.fact_orders f
JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
GROUP BY d.year, d.quarter
ORDER BY d.year, d.quarter;

-- Expected: Q4 typically strongest; YoY growth or decline visible.
