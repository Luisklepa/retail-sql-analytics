-- =============================================================================
-- retail-sql-analytics | Schema Definition
-- Creates retail schema, staging table, and analytical star model
-- =============================================================================

-- Drop existing objects (idempotent)
DROP SCHEMA IF EXISTS retail CASCADE;
CREATE SCHEMA retail;
SET search_path TO retail;

-- =============================================================================
-- STAGING: Raw import from Excel (matches Superstore structure)
-- =============================================================================

CREATE TABLE retail.staging_superstore (
    row_id           VARCHAR(50),
    order_id         VARCHAR(50),
    order_date       VARCHAR(50),
    ship_date        VARCHAR(50),
    ship_mode        VARCHAR(50),
    customer_id      VARCHAR(50),
    customer_name    VARCHAR(255),
    segment          VARCHAR(50),
    country          VARCHAR(100),
    city             VARCHAR(100),
    state            VARCHAR(100),
    postal_code      VARCHAR(20),
    region           VARCHAR(50),
    product_id       VARCHAR(50),
    category         VARCHAR(100),
    sub_category     VARCHAR(100),
    product_name     VARCHAR(500),
    sales            VARCHAR(50),
    quantity         VARCHAR(50),
    discount         VARCHAR(50),
    profit           VARCHAR(50),
    loaded_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

COMMENT ON TABLE retail.staging_superstore IS 'Raw staging table; all columns as VARCHAR for flexible Excel import';

-- =============================================================================
-- DIMENSION: Calendar (generated in 02_transform.sql, structure here)
-- =============================================================================

CREATE TABLE retail.dim_date (
    date_sk       SERIAL PRIMARY KEY,
    full_date     DATE NOT NULL UNIQUE,
    year          SMALLINT NOT NULL,
    quarter       SMALLINT NOT NULL,
    month         SMALLINT NOT NULL,
    month_name    VARCHAR(20) NOT NULL,
    day_of_week   SMALLINT NOT NULL,
    day_of_week_name VARCHAR(10) NOT NULL,
    is_weekend    BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX idx_dim_date_full_date ON retail.dim_date (full_date);
CREATE INDEX idx_dim_date_year_month ON retail.dim_date (year, month);

COMMENT ON TABLE retail.dim_date IS 'Calendar dimension for date-based analytics';

-- =============================================================================
-- DIMENSION: Customer
-- =============================================================================

CREATE TABLE retail.dim_customer (
    customer_sk   SERIAL PRIMARY KEY,
    customer_id   VARCHAR(50) NOT NULL UNIQUE,
    customer_name VARCHAR(255) NOT NULL,
    segment       VARCHAR(50) NOT NULL
);

CREATE INDEX idx_dim_customer_customer_id ON retail.dim_customer (customer_id);

COMMENT ON TABLE retail.dim_customer IS 'Customer dimension with segment (Consumer, Corporate, Home Office)';

-- =============================================================================
-- DIMENSION: Product
-- =============================================================================

CREATE TABLE retail.dim_product (
    product_sk    SERIAL PRIMARY KEY,
    product_id    VARCHAR(50) NOT NULL UNIQUE,
    product_name  VARCHAR(500) NOT NULL,
    category      VARCHAR(100) NOT NULL,
    sub_category  VARCHAR(100) NOT NULL
);

CREATE INDEX idx_dim_product_product_id ON retail.dim_product (product_id);
CREATE INDEX idx_dim_product_category ON retail.dim_product (category);

COMMENT ON TABLE retail.dim_product IS 'Product dimension with category hierarchy';

-- =============================================================================
-- DIMENSION: Geography
-- =============================================================================

CREATE TABLE retail.dim_geo (
    geo_sk       SERIAL PRIMARY KEY,
    city         VARCHAR(100) NOT NULL,
    state        VARCHAR(100) NOT NULL,
    region       VARCHAR(50) NOT NULL,
    postal_code  VARCHAR(20),
    country      VARCHAR(100) NOT NULL DEFAULT 'United States',
    UNIQUE (city, state, postal_code)
);

CREATE INDEX idx_dim_geo_region ON retail.dim_geo (region);
CREATE INDEX idx_dim_geo_state ON retail.dim_geo (state);

COMMENT ON TABLE retail.dim_geo IS 'Geographic dimension (city, state, region)';

-- =============================================================================
-- FACT: Orders (order line level)
-- =============================================================================

CREATE TABLE retail.fact_orders (
    order_line_sk  SERIAL PRIMARY KEY,
    order_id       VARCHAR(50) NOT NULL,
    order_date_sk  INT NOT NULL REFERENCES retail.dim_date (date_sk),
    ship_date_sk   INT REFERENCES retail.dim_date (date_sk),
    customer_sk    INT NOT NULL REFERENCES retail.dim_customer (customer_sk),
    product_sk     INT NOT NULL REFERENCES retail.dim_product (product_sk),
    geo_sk         INT NOT NULL REFERENCES retail.dim_geo (geo_sk),
    ship_mode      VARCHAR(50),
    sales          NUMERIC(12, 2) NOT NULL,
    quantity       INT NOT NULL,
    discount       NUMERIC(5, 4) NOT NULL DEFAULT 0,
    profit         NUMERIC(12, 2) NOT NULL
);

-- Indexes for common query patterns
CREATE INDEX idx_fact_orders_order_id ON retail.fact_orders (order_id);
CREATE INDEX idx_fact_orders_order_date_sk ON retail.fact_orders (order_date_sk);
CREATE INDEX idx_fact_orders_customer_sk ON retail.fact_orders (customer_sk);
CREATE INDEX idx_fact_orders_product_sk ON retail.fact_orders (product_sk);
CREATE INDEX idx_fact_orders_geo_sk ON retail.fact_orders (geo_sk);
CREATE INDEX idx_fact_orders_order_date_customer ON retail.fact_orders (order_date_sk, customer_sk);

COMMENT ON TABLE retail.fact_orders IS 'Fact table: one row per order line with sales, profit, quantity, discount';

-- =============================================================================
-- Optional: Returns staging (if Returns sheet exists in Excel)
-- =============================================================================

CREATE TABLE IF NOT EXISTS retail.staging_returns (
    order_id    VARCHAR(50),
    returned    VARCHAR(20),
    loaded_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

COMMENT ON TABLE retail.staging_returns IS 'Optional: returns data if Excel has Returns sheet';
