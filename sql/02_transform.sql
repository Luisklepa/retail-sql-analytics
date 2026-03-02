-- =============================================================================
-- retail-sql-analytics | Transform: Staging → Star Schema
-- Cleans, normalizes, and loads from staging to analytical tables
-- =============================================================================

SET search_path TO retail;

-- =============================================================================
-- 1. Populate dim_date (calendar) for date range in staging
-- Supports YYYY-MM-DD and MM/DD/YYYY date formats from Excel
-- =============================================================================

WITH parsed_dates AS (
    SELECT
        CASE
            WHEN TRIM(order_date) ~ '^\d{4}-\d{1,2}-\d{1,2}' THEN TO_DATE(TRIM(order_date), 'YYYY-MM-DD')
            WHEN TRIM(order_date) ~ '^\d{1,2}/\d{1,2}/\d{4}' THEN TO_DATE(TRIM(order_date), 'MM/DD/YYYY')
            ELSE NULL
        END AS ord_date
    FROM retail.staging_superstore
    WHERE NULLIF(TRIM(order_date), '') IS NOT NULL
),
date_range AS (
    SELECT
        COALESCE(MIN(ord_date), '2015-01-01'::DATE) AS min_d,
        COALESCE(MAX(ord_date), '2025-12-31'::DATE) AS max_d
    FROM parsed_dates
)
INSERT INTO retail.dim_date (full_date, year, quarter, month, month_name, day_of_week, day_of_week_name, is_weekend)
SELECT
    d::DATE,
    EXTRACT(YEAR FROM d)::SMALLINT,
    EXTRACT(QUARTER FROM d)::SMALLINT,
    EXTRACT(MONTH FROM d)::SMALLINT,
    TRIM(TO_CHAR(d, 'Month')),
    EXTRACT(DOW FROM d)::SMALLINT,
    TO_CHAR(d, 'Dy'),
    EXTRACT(DOW FROM d) IN (0, 6)
FROM date_range,
     generate_series(min_d, max_d, '1 day'::INTERVAL) AS d
ON CONFLICT (full_date) DO NOTHING;

-- =============================================================================
-- 2. Populate dim_customer (deduplicated)
-- =============================================================================

INSERT INTO retail.dim_customer (customer_id, customer_name, segment)
SELECT DISTINCT ON (NULLIF(TRIM(customer_id), ''))
    NULLIF(TRIM(customer_id), ''),
    COALESCE(NULLIF(TRIM(customer_name), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(segment), ''), 'Consumer')
FROM retail.staging_superstore
WHERE NULLIF(TRIM(customer_id), '') IS NOT NULL
ORDER BY NULLIF(TRIM(customer_id), '')
ON CONFLICT (customer_id) DO NOTHING;

-- =============================================================================
-- 3. Populate dim_product (deduplicated)
-- =============================================================================

INSERT INTO retail.dim_product (product_id, product_name, category, sub_category)
SELECT DISTINCT ON (NULLIF(TRIM(product_id), ''))
    NULLIF(TRIM(product_id), ''),
    COALESCE(NULLIF(TRIM(product_name), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(category), ''), 'Other'),
    COALESCE(NULLIF(TRIM(sub_category), ''), 'Other')
FROM retail.staging_superstore
WHERE NULLIF(TRIM(product_id), '') IS NOT NULL
ORDER BY NULLIF(TRIM(product_id), '')
ON CONFLICT (product_id) DO NOTHING;

-- =============================================================================
-- 4. Populate dim_geo (deduplicated)
-- =============================================================================

INSERT INTO retail.dim_geo (city, state, region, postal_code, country)
SELECT DISTINCT ON (
    COALESCE(NULLIF(TRIM(city), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(state), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(postal_code), ''), '00000')
)
    COALESCE(NULLIF(TRIM(city), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(state), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(region), ''), 'Unknown'),
    COALESCE(NULLIF(TRIM(postal_code), ''), '00000'),
    COALESCE(NULLIF(TRIM(country), ''), 'United States')
FROM retail.staging_superstore
WHERE NULLIF(TRIM(city), '') IS NOT NULL
   OR NULLIF(TRIM(state), '') IS NOT NULL
ORDER BY 1, 2, 3
ON CONFLICT (city, state, postal_code) DO NOTHING;

-- Handle rows with missing geo: insert default if needed
INSERT INTO retail.dim_geo (city, state, region, postal_code, country)
SELECT 'Unknown', 'Unknown', 'Unknown', '00000', 'United States'
WHERE NOT EXISTS (SELECT 1 FROM retail.dim_geo WHERE city = 'Unknown' AND state = 'Unknown');

-- =============================================================================
-- 5. Populate fact_orders (with FK lookups)
-- =============================================================================

-- Truncate fact for idempotent re-run
TRUNCATE retail.fact_orders RESTART IDENTITY;

INSERT INTO retail.fact_orders (
    order_id,
    order_date_sk,
    ship_date_sk,
    customer_sk,
    product_sk,
    geo_sk,
    ship_mode,
    sales,
    quantity,
    discount,
    profit
)
SELECT
    NULLIF(TRIM(s.order_id), ''),
    dd_order.date_sk,
    dd_ship.date_sk,
    dc.customer_sk,
    dp.product_sk,
    COALESCE(dg.geo_sk, (SELECT geo_sk FROM retail.dim_geo WHERE city = 'Unknown' AND state = 'Unknown' LIMIT 1)),
    COALESCE(NULLIF(TRIM(s.ship_mode), ''), 'Standard Class'),
    NULLIF(REGEXP_REPLACE(COALESCE(TRIM(s.sales), '0'), '[^0-9.-]', '', 'g'), '')::NUMERIC(12, 2),
    GREATEST(0, COALESCE(NULLIF(REGEXP_REPLACE(COALESCE(TRIM(s.quantity), '0'), '[^0-9]', '', 'g'), '')::INT, 0)),
    LEAST(1, GREATEST(0, COALESCE(NULLIF(REGEXP_REPLACE(COALESCE(TRIM(s.discount), '0'), '[^0-9.]', '', 'g'), '')::NUMERIC(5, 4), 0))),
    COALESCE(NULLIF(REGEXP_REPLACE(COALESCE(TRIM(s.profit), '0'), '[^0-9.-]', '', 'g'), '')::NUMERIC(12, 2), 0)
FROM retail.staging_superstore s
JOIN retail.dim_date dd_order
    ON dd_order.full_date = CASE
        WHEN TRIM(s.order_date) ~ '^\d{4}-\d{1,2}-\d{1,2}' THEN TO_DATE(TRIM(s.order_date), 'YYYY-MM-DD')
        WHEN TRIM(s.order_date) ~ '^\d{1,2}/\d{1,2}/\d{4}' THEN TO_DATE(TRIM(s.order_date), 'MM/DD/YYYY')
        ELSE NULL
    END
JOIN retail.dim_customer dc
    ON dc.customer_id = NULLIF(TRIM(s.customer_id), '')
JOIN retail.dim_product dp
    ON dp.product_id = NULLIF(TRIM(s.product_id), '')
LEFT JOIN retail.dim_geo dg
    ON dg.city = COALESCE(NULLIF(TRIM(s.city), ''), 'Unknown')
   AND dg.state = COALESCE(NULLIF(TRIM(s.state), ''), 'Unknown')
   AND (dg.postal_code = COALESCE(NULLIF(TRIM(s.postal_code), ''), '00000')
        OR (s.postal_code IS NULL AND dg.postal_code = '00000'))
LEFT JOIN retail.dim_date dd_ship
    ON dd_ship.full_date = CASE
        WHEN NULLIF(TRIM(s.ship_date), '') IS NOT NULL AND TRIM(s.ship_date) ~ '^\d{4}-\d{1,2}-\d{1,2}' THEN TO_DATE(TRIM(s.ship_date), 'YYYY-MM-DD')
        WHEN NULLIF(TRIM(s.ship_date), '') IS NOT NULL AND TRIM(s.ship_date) ~ '^\d{1,2}/\d{1,2}/\d{4}' THEN TO_DATE(TRIM(s.ship_date), 'MM/DD/YYYY')
        ELSE dd_order.full_date
    END
WHERE NULLIF(TRIM(s.order_id), '') IS NOT NULL
  AND NULLIF(TRIM(s.order_date), '') IS NOT NULL
  AND (TRIM(s.order_date) ~ '^\d{4}-\d{1,2}-\d{1,2}' OR TRIM(s.order_date) ~ '^\d{1,2}/\d{1,2}/\d{4}')
  AND NULLIF(TRIM(s.customer_id), '') IS NOT NULL
  AND NULLIF(TRIM(s.product_id), '') IS NOT NULL;

-- Fix ship_date_sk for rows where ship date was missing: use order_date
UPDATE retail.fact_orders fo
SET ship_date_sk = fo.order_date_sk
WHERE fo.ship_date_sk IS NULL;
