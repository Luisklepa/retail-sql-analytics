-- =============================================================================
-- retail-sql-analytics | Advanced Analysis
-- RFM, Pareto, loss-making products, discount vs profit
-- 10+ advanced queries with CTEs
-- =============================================================================

SET search_path TO retail;

-- =============================================================================
-- 1. Customer Segmentation (RFM-style)
-- Recency: days since last order | Frequency: order count | Monetary: total revenue
-- =============================================================================

WITH customer_metrics AS (
    SELECT
        f.customer_sk,
        c.customer_id,
        c.customer_name,
        MAX(d.full_date) AS last_order_date,
        (SELECT MAX(full_date) FROM retail.dim_date) AS max_date,
        COUNT(DISTINCT f.order_id) AS order_count,
        SUM(f.sales) AS total_revenue,
        SUM(f.profit) AS total_profit
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY f.customer_sk, c.customer_id, c.customer_name
),
rfm_scores AS (
    SELECT
        *,
        EXTRACT(DAY FROM (max_date - last_order_date))::INT AS recency_days,
        NTILE(5) OVER (ORDER BY last_order_date DESC) AS r_score,
        NTILE(5) OVER (ORDER BY order_count) AS f_score,
        NTILE(5) OVER (ORDER BY total_revenue) AS m_score
    FROM customer_metrics
)
SELECT
    customer_id,
    customer_name,
    recency_days,
    order_count,
    total_revenue,
    total_profit,
    r_score,
    f_score,
    m_score,
    CASE
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
        WHEN r_score >= 4 AND f_score <= 2 THEN 'New Customers'
        WHEN r_score <= 2 AND f_score >= 4 THEN 'At Risk'
        WHEN r_score <= 2 AND f_score <= 2 THEN 'Hibernating'
        ELSE 'Regular'
    END AS segment
FROM rfm_scores
ORDER BY total_revenue DESC;


-- =============================================================================
-- 2. Pareto 80/20: Customers contributing 80% of revenue
-- =============================================================================

WITH customer_revenue AS (
    SELECT
        c.customer_id,
        c.customer_name,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    GROUP BY c.customer_id, c.customer_name
),
revenue_ranked AS (
    SELECT
        *,
        SUM(revenue) OVER (ORDER BY revenue DESC) AS running_total,
        SUM(revenue) OVER () AS grand_total
    FROM customer_revenue
)
SELECT
    customer_id,
    customer_name,
    revenue,
    ROUND(100.0 * running_total / grand_total, 2) AS cumulative_pct
FROM revenue_ranked
WHERE 100.0 * running_total / grand_total <= 80
ORDER BY revenue DESC;


-- =============================================================================
-- 3. Loss-Making Products (profit < 0)
-- =============================================================================

WITH product_profit AS (
    SELECT
        p.product_id,
        p.product_name,
        p.category,
        p.sub_category,
        SUM(f.sales) AS revenue,
        SUM(f.profit) AS profit,
        SUM(f.quantity) AS quantity_sold
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.product_id, p.product_name, p.category, p.sub_category
)
SELECT
    product_id,
    product_name,
    category,
    sub_category,
    revenue,
    profit,
    quantity_sold,
    RANK() OVER (ORDER BY profit ASC) AS loss_rank
FROM product_profit
WHERE profit < 0
ORDER BY profit ASC;


-- =============================================================================
-- 4. Discount vs Profit Analysis (bucketed discount levels)
-- =============================================================================

WITH discount_buckets AS (
    SELECT
        CASE
            WHEN discount = 0 THEN '0%'
            WHEN discount <= 0.10 THEN '1-10%'
            WHEN discount <= 0.20 THEN '11-20%'
            WHEN discount <= 0.30 THEN '21-30%'
            WHEN discount <= 0.40 THEN '31-40%'
            ELSE '41%+'
        END AS discount_bucket,
        sales,
        profit,
        quantity
    FROM retail.fact_orders
)
SELECT
    discount_bucket,
    COUNT(*) AS line_count,
    ROUND(SUM(sales), 2) AS total_revenue,
    ROUND(SUM(profit), 2) AS total_profit,
    ROUND(100.0 * SUM(profit) / NULLIF(SUM(sales), 0), 2) AS margin_pct,
    ROUND(AVG(profit), 2) AS avg_profit_per_line
FROM discount_buckets
GROUP BY discount_bucket
ORDER BY MIN(CASE discount_bucket
    WHEN '0%' THEN 0
    WHEN '1-10%' THEN 1
    WHEN '11-20%' THEN 2
    WHEN '21-30%' THEN 3
    WHEN '31-40%' THEN 4
    ELSE 5
END);


-- =============================================================================
-- 5. Repeat Customers: Customers with 2+ orders
-- =============================================================================

WITH order_counts AS (
    SELECT
        customer_sk,
        COUNT(DISTINCT order_id) AS order_count
    FROM retail.fact_orders
    GROUP BY customer_sk
)
SELECT
    COUNT(*) FILTER (WHERE order_count >= 2) AS repeat_customers,
    COUNT(*) AS total_customers,
    ROUND(100.0 * COUNT(*) FILTER (WHERE order_count >= 2) / NULLIF(COUNT(*), 0), 2) AS repeat_pct
FROM order_counts;


-- =============================================================================
-- 6. Category Performance by Region (pivot-style)
-- =============================================================================

WITH cat_region AS (
    SELECT
        g.region,
        p.category,
        SUM(f.profit) AS profit
    FROM retail.fact_orders f
    JOIN retail.dim_geo g ON f.geo_sk = g.geo_sk
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY g.region, p.category
)
SELECT
    region,
    MAX(CASE category WHEN 'Furniture' THEN profit END) AS furniture_profit,
    MAX(CASE category WHEN 'Office Supplies' THEN profit END) AS office_supplies_profit,
    MAX(CASE category WHEN 'Technology' THEN profit END) AS technology_profit,
    SUM(profit) AS total_profit
FROM cat_region
GROUP BY region
ORDER BY total_profit DESC;


-- =============================================================================
-- 7. Top 10 Products by Revenue
-- =============================================================================

WITH product_revenue AS (
    SELECT
        p.product_id,
        p.product_name,
        p.category,
        SUM(f.sales) AS revenue,
        SUM(f.profit) AS profit
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.product_id, p.product_name, p.category
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY revenue DESC) AS rn
    FROM product_revenue
)
SELECT product_id, product_name, category, revenue, profit, rn AS rank
FROM ranked
WHERE rn <= 10;


-- =============================================================================
-- 8. Ship Mode Performance (delivery speed vs margin)
-- =============================================================================

SELECT
    ship_mode,
    COUNT(DISTINCT order_id) AS orders,
    ROUND(SUM(sales), 2) AS revenue,
    ROUND(SUM(profit), 2) AS profit,
    ROUND(100.0 * SUM(profit) / NULLIF(SUM(sales), 0), 2) AS margin_pct
FROM retail.fact_orders
GROUP BY ship_mode
ORDER BY revenue DESC;


-- =============================================================================
-- 9. Segment Mix Over Time (monthly)
-- =============================================================================

WITH monthly_segment AS (
    SELECT
        d.year,
        d.month,
        c.segment,
        SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    JOIN retail.dim_customer c ON f.customer_sk = c.customer_sk
    GROUP BY d.year, d.month, c.segment
)
SELECT
    year,
    month,
    segment,
    revenue,
    ROUND(100.0 * revenue / SUM(revenue) OVER (PARTITION BY year, month), 2) AS pct_of_month
FROM monthly_segment
ORDER BY year, month, revenue DESC;


-- =============================================================================
-- 10. Sub-Category Loss Analysis (which sub-categories lose money?)
-- =============================================================================

WITH subcat_profit AS (
    SELECT
        p.sub_category,
        p.category,
        SUM(f.profit) AS total_profit,
        SUM(f.sales) AS total_sales
    FROM retail.fact_orders f
    JOIN retail.dim_product p ON f.product_sk = p.product_sk
    GROUP BY p.sub_category, p.category
)
SELECT
    sub_category,
    category,
    total_profit,
    total_sales,
    ROUND(100.0 * total_profit / NULLIF(total_sales, 0), 2) AS margin_pct
FROM subcat_profit
WHERE total_profit < 0
ORDER BY total_profit ASC;


-- =============================================================================
-- 11. Customer Concentration: Top 20 customers % of revenue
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
        SUM(revenue) OVER () AS total_revenue
    FROM customer_rev
)
SELECT
    SUM(revenue) AS top20_revenue,
    MAX(total_revenue) AS total_revenue,
    ROUND(100.0 * SUM(revenue) / MAX(total_revenue), 2) AS top20_pct
FROM ranked
WHERE rn <= 20;


-- =============================================================================
-- 12. State-Level Profitability Ranking
-- =============================================================================

WITH state_profit AS (
    SELECT
        g.state,
        g.region,
        SUM(f.sales) AS revenue,
        SUM(f.profit) AS profit
    FROM retail.fact_orders f
    JOIN retail.dim_geo g ON f.geo_sk = g.geo_sk
    GROUP BY g.state, g.region
)
SELECT
    state,
    region,
    revenue,
    profit,
    ROUND(100.0 * profit / NULLIF(revenue, 0), 2) AS margin_pct,
    RANK() OVER (ORDER BY profit DESC) AS profit_rank
FROM state_profit
ORDER BY profit_rank;
