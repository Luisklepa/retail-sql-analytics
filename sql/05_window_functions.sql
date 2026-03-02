-- =============================================================================
-- retail-sql-analytics | Window Functions
-- 12+ real examples demonstrating LAG, LEAD, ROW_NUMBER, running totals, etc.
-- =============================================================================

SET search_path TO retail;

-- =============================================================================
-- 1. Running Total of Revenue (cumulative sum by order date)
-- Demonstrates: SUM() OVER (ORDER BY ...)
-- =============================================================================

WITH daily_revenue AS (
    SELECT
        d.full_date,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY d.full_date
)
SELECT
    full_date,
    revenue,
    SUM(revenue) OVER (ORDER BY full_date) AS running_total
FROM daily_revenue
ORDER BY full_date;


-- =============================================================================
-- 2. Rolling 3-Month Revenue
-- Demonstrates: SUM() OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)
-- =============================================================================

WITH monthly_revenue AS (
    SELECT
        d.year,
        d.month,
        DATE_TRUNC('month', d.full_date)::DATE AS month_start,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY d.year, d.month, d.full_date
),
monthly_agg AS (
    SELECT year, month, month_start, SUM(revenue) AS revenue
    FROM monthly_revenue
    GROUP BY year, month, month_start
)
SELECT
    year,
    month,
    month_start,
    revenue AS month_revenue,
    SUM(revenue) OVER (ORDER BY month_start ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS rolling_3m_revenue
FROM monthly_agg
ORDER BY month_start;


-- =============================================================================
-- 3. MoM Growth Using LAG
-- Demonstrates: LAG() for previous period comparison
-- =============================================================================

WITH monthly_revenue AS (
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
    LAG(revenue) OVER (ORDER BY month_start) AS prev_month_revenue,
    revenue - LAG(revenue) OVER (ORDER BY month_start) AS mom_change,
    ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month_start))
          / NULLIF(LAG(revenue) OVER (ORDER BY month_start), 0), 2) AS mom_growth_pct
FROM monthly_revenue
ORDER BY month_start;


-- =============================================================================
-- 4. Top-N Per Group: Top 3 Products per Category by Revenue
-- Demonstrates: ROW_NUMBER() OVER (PARTITION BY ... ORDER BY ...)
-- =============================================================================

WITH product_revenue AS (
    SELECT
        p.category,
        p.product_id,
        p.product_name,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.category, p.product_id, p.product_name
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY category ORDER BY revenue DESC) AS rn
    FROM product_revenue
)
SELECT category, product_id, product_name, revenue, rn AS rank
FROM ranked
WHERE rn <= 3
ORDER BY category, rn;


-- =============================================================================
-- 5. Customer Repeat Purchase Gap (days between orders) using LAG
-- Demonstrates: LAG() for time delta between consecutive events
-- =============================================================================

WITH order_dates AS (
    SELECT
        f.customer_sk,
        c.customer_id,
        d.full_date AS order_date,
        LAG(d.full_date) OVER (PARTITION BY f.customer_sk ORDER BY d.full_date) AS prev_order_date
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY f.customer_sk, c.customer_id, d.full_date
)
SELECT
    customer_id,
    order_date,
    prev_order_date,
    (order_date - prev_order_date) AS days_between_orders
FROM order_dates
WHERE prev_order_date IS NOT NULL
ORDER BY days_between_orders DESC
LIMIT 20;


-- =============================================================================
-- 6. First and Last Purchase Date per Customer
-- Demonstrates: MIN/MAX as window (or FIRST_VALUE/LAST_VALUE)
-- =============================================================================

WITH customer_orders AS (
    SELECT
        c.customer_id,
        d.full_date AS order_date
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY c.customer_id, d.full_date
)
SELECT
    customer_id,
    MIN(order_date) AS first_purchase_date,
    MAX(order_date) AS last_purchase_date,
    COUNT(*) AS order_count
FROM customer_orders
GROUP BY customer_id
ORDER BY order_count DESC
LIMIT 15;


-- =============================================================================
-- 7. FIRST_VALUE / LAST_VALUE: First and Last Order Amount per Customer
-- Demonstrates: FIRST_VALUE, LAST_VALUE with frame
-- =============================================================================

WITH order_totals AS (
    SELECT
        c.customer_id,
        f.order_id,
        MIN(d.full_date) AS order_date,
        SUM(f.sales) AS order_total
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY c.customer_id, f.order_id
),
with_first_last AS (
    SELECT
        customer_id,
        order_date,
        order_total,
        FIRST_VALUE(order_total) OVER (PARTITION BY customer_id ORDER BY order_date) AS first_order_amount,
        LAST_VALUE(order_total) OVER (PARTITION BY customer_id ORDER BY order_date
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_order_amount
    FROM order_totals
)
SELECT DISTINCT ON (customer_id)
    customer_id,
    first_order_amount,
    last_order_amount
FROM with_first_last
ORDER BY customer_id, order_date DESC
LIMIT 15;


-- =============================================================================
-- 8. Cohort Month + Simple Retention (customers active in cohort month vs next)
-- Demonstrates: Cohort analysis with window functions
-- =============================================================================

WITH first_purchase AS (
    SELECT
        f.customer_sk,
        MIN(d.full_date) AS cohort_date
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY f.customer_sk
),
cohort_month AS (
    SELECT
        fp.customer_sk,
        DATE_TRUNC('month', fp.cohort_date)::DATE AS cohort_month
    FROM first_purchase fp
),
monthly_active AS (
    SELECT
        f.customer_sk,
        DATE_TRUNC('month', d.full_date)::DATE AS activity_month
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY f.customer_sk, DATE_TRUNC('month', d.full_date)
)
SELECT
    cm.cohort_month,
    COUNT(DISTINCT cm.customer_sk) AS cohort_size,
    COUNT(DISTINCT CASE WHEN ma.activity_month = cm.cohort_month THEN ma.customer_sk END) AS m0_active,
    COUNT(DISTINCT CASE WHEN ma.activity_month = (cm.cohort_month + INTERVAL '1 month')::DATE THEN ma.customer_sk END) AS m1_retained,
    ROUND(100.0 * COUNT(DISTINCT CASE WHEN ma.activity_month = (cm.cohort_month + INTERVAL '1 month')::DATE THEN ma.customer_sk END)
          / NULLIF(COUNT(DISTINCT cm.customer_sk), 0), 2) AS m1_retention_pct
FROM cohort_month cm
LEFT JOIN monthly_active ma ON cm.customer_sk = ma.customer_sk
GROUP BY cm.cohort_month
ORDER BY cm.cohort_month;


-- =============================================================================
-- 9. RANK vs DENSE_RANK: Product Ranking by Profit
-- Demonstrates: RANK (gaps) vs DENSE_RANK (no gaps)
-- =============================================================================

WITH product_profit AS (
    SELECT
        p.product_id,
        p.product_name,
        SUM(f.profit) AS profit
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.product_id, p.product_name
)
SELECT
    product_id,
    product_name,
    profit,
    RANK() OVER (ORDER BY profit DESC) AS rank_with_gaps,
    DENSE_RANK() OVER (ORDER BY profit DESC) AS dense_rank
FROM product_profit
ORDER BY profit DESC
LIMIT 15;


-- =============================================================================
-- 10. LEAD: Next Order Date (for gap analysis)
-- Demonstrates: LEAD() for look-ahead
-- =============================================================================

WITH customer_order_sequence AS (
    SELECT
        c.customer_id,
        d.full_date AS order_date,
        LEAD(d.full_date) OVER (PARTITION BY f.customer_sk ORDER BY d.full_date) AS next_order_date
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY f.customer_sk, c.customer_id, d.full_date
)
SELECT customer_id, order_date, next_order_date,
       (next_order_date - order_date) AS days_to_next_order
FROM customer_order_sequence
WHERE next_order_date IS NOT NULL
ORDER BY days_to_next_order
LIMIT 15;


-- =============================================================================
-- 11. NTILE: Quartile Segmentation of Customers by Revenue
-- Demonstrates: NTILE(4) for quartiles
-- =============================================================================

WITH customer_revenue AS (
    SELECT
        c.customer_id,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    GROUP BY c.customer_id
)
SELECT
    customer_id,
    revenue,
    NTILE(4) OVER (ORDER BY revenue) AS revenue_quartile,
    CASE NTILE(4) OVER (ORDER BY revenue)
        WHEN 1 THEN 'Q1 (Low)'
        WHEN 2 THEN 'Q2'
        WHEN 3 THEN 'Q3'
        ELSE 'Q4 (High)'
    END AS segment
FROM customer_revenue
ORDER BY revenue DESC
LIMIT 20;


-- =============================================================================
-- 12. Running Average (7-day moving average of daily revenue)
-- Demonstrates: AVG() OVER (ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
-- =============================================================================

WITH daily_revenue AS (
    SELECT
        d.full_date,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY d.full_date
)
SELECT
    full_date,
    revenue,
    AVG(revenue) OVER (ORDER BY full_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS running_7d_avg
FROM daily_revenue
ORDER BY full_date;


-- =============================================================================
-- 13. Percent Rank: Where does each product sit in the profit distribution?
-- Demonstrates: PERCENT_RANK()
-- =============================================================================

WITH product_profit AS (
    SELECT
        p.product_id,
        p.product_name,
        SUM(f.profit) AS profit
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.product_id, p.product_name
)
SELECT
    product_id,
    product_name,
    profit,
    ROUND(100.0 * PERCENT_RANK() OVER (ORDER BY profit), 2) AS percent_rank_pct
FROM product_profit
ORDER BY profit DESC
LIMIT 15;
