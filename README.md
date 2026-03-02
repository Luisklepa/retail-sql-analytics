# retail-sql-analytics

**PostgreSQL Analytics Project | Retail Performance | Technical Data Analyst Portfolio**

A production-ready SQL analytics repository demonstrating intermediate-to-advanced PostgreSQL skills for retail business intelligence. Built on the Superstore dataset with a full ETL pipeline, star schema, KPIs, and advanced analytical queries.

_Proyecto de analítica SQL en PostgreSQL orientado a **performance retail**, mostrando habilidades intermedias–avanzadas de SQL para BI: pipeline ETL completo, modelo estrella, KPIs y consultas analíticas avanzadas sobre el dataset Superstore._

---

## Quick Start

```bash
# 1. Start PostgreSQL
docker compose up -d

# 2. Create schema
psql -h localhost -U postgres -d retail -f sql/01_schema.sql

# 3. Load data (place superstore.xls in project root first)
pip install -r requirements.txt
python src/load_superstore.py

# 4. Transform to star schema
psql -h localhost -U postgres -d retail -f sql/02_transform.sql

# 5. Run KPI queries
psql -h localhost -U postgres -d retail -f sql/03_kpi_queries.sql
```

**Windows (PowerShell):** Set `$env:DATABASE_URL="postgresql://postgres:postgres@localhost:5432/retail"` before step 3.

---

## Example Outputs

### 1. KPI Dashboard (single query)

| total_revenue | total_profit | margin_pct | total_orders | total_customers | aov |
|---------------|--------------|------------|--------------|-----------------|-----|
| 2,297,201.09  | 286,397.02   | 12.47      | 5,009        | 793             | 458.58 |

*Source: `sql/03_kpi_queries.sql` — KPI 9*

---

### 2. Profit by Region & Category

| region | category        | revenue    | profit    | margin_pct |
|--------|-----------------|------------|-----------|------------|
| West   | Technology      | 725,458.25 | 145,454.0 | 20.05      |
| East   | Office Supplies | 263,396.31 | 42,892.2  | 16.29      |
| West   | Furniture       | 212,749.05 | 18,450.2  | 8.67       |
| South  | Technology      | 165,210.05 | -3,201.5  | -1.94      |

*Source: `sql/03_kpi_queries.sql` — KPI 8*

---

### 3. Pareto 80/20 — Top customers by revenue (cumulative %)

| customer_id | customer_name   | revenue   | cumulative_pct |
|-------------|-----------------|-----------|-----------------|
| SM-20320    | Sean Miller     | 74,052.99 | 3.22            |
| TC-20980    | Tamara Chand    | 67,899.99 | 6.18            |
| RB-19360    | Raymond Buch    | 54,179.99 | 8.53            |
| ...         | ...             | ...       | ...             |
| *(top ~80 customers reach 80% of total revenue)* |

*Source: `sql/04_advanced_analysis.sql` — Query 2*

---

### Highlighted Query: MoM Revenue Growth (LAG)

```sql
-- From sql/05_window_functions.sql (Query 3)
WITH monthly_revenue AS (
    SELECT DATE_TRUNC('month', d.full_date)::DATE AS month_start,
           SUM(f.sales) AS revenue
    FROM retail.fact_orders f
    JOIN retail.dim_date d ON f.order_date_sk = d.date_sk
    GROUP BY DATE_TRUNC('month', d.full_date)
)
SELECT month_start, revenue,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month_start))
             / NULLIF(LAG(revenue) OVER (ORDER BY month_start), 0), 2) AS mom_growth_pct
FROM monthly_revenue ORDER BY month_start;
```

| month_start | revenue   | mom_growth_pct |
|-------------|-----------|----------------|
| 2016-01-01  | 48,587.45 | (null)         |
| 2016-02-01  | 45,421.31 | -6.52          |
| 2016-03-01  | 60,091.05 | 32.33          |
| 2016-04-01  | 56,480.80 | -6.01          |

---

## Key Findings

**Problem:** A retail business needs visibility into profitability by region, product, and customer—and to identify where discounts erode margin.

**Findings:**

- **South Technology loses money** — margin -1.94% vs +20% in West. Pricing or cost structure needs review.
- **Discounts >20% destroy margin** — bucketed analysis shows profit drops sharply above 20% discount; promotions should be capped.
- **20% of customers drive ~80% of revenue** — Pareto concentration; focus retention and upsell on top accounts.
- **Loss-making products exist** — specific SKUs (especially in Binders, Tables) are sold at a loss; candidates for price increase or discontinuation.

**Impact:** Adjusting pricing on loss-making products and capping discount depth could recover significant profit. Prioritizing top customers reduces churn risk.

**Recommendation:** (1) Review South Technology pricing and costs; (2) Cap promotional discounts at 20%; (3) Build retention program for Pareto top customers; (4) Audit loss-making SKUs for pricing or assortment changes.

---

## Relevance for Data / BI roles

This project is intended as an **SQL technical portfolio piece for Data Analyst / BI positions**, because it:

- Demonstrates **intermediate–advanced SQL** in PostgreSQL (CTEs, window functions, dimensional modeling).
- Translates **business questions** (discounts, customer concentration, loss-making products) into concrete queries.
- Connects technical results to **business recommendations** (pricing adjustments, discount policy, focus on key customers).

## Typical BI usage

The queries in this repository can be used to feed:

- **Profitability and discount dashboards** (Power BI, Tableau, etc.).
- **Key customer / Pareto 80–20 views** for sales and account management teams.
- Reusable semantic models or views in a BI tool, based on `sql/06_business_questions.sql`.

---

## Business Context

This project models **retail performance analytics** for a US-based superstore selling Office Supplies, Furniture, and Technology across four regions (North, East, South, West). The analyses support:

- Revenue and profitability tracking
- Customer segmentation and retention
- Product performance and loss-making SKU identification
- Discount effectiveness and margin analysis
- Pareto (80/20) customer concentration

---

## Data Model

### ERD (Textual)

```
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│   dim_customer  │     │   dim_product   │     │    dim_geo      │
├─────────────────┤     ├─────────────────┤     ├─────────────────┤
│ customer_sk (PK)│     │ product_sk (PK) │     │ geo_sk (PK)     │
│ customer_id     │     │ product_id      │     │ city            │
│ customer_name   │     │ product_name    │     │ state           │
│ segment         │     │ category        │     │ region          │
└────────┬────────┘     │ sub_category    │     │ postal_code     │
         │              └────────┬────────┘     └────────┬────────┘
         │                       │                       │
         │              ┌────────┴───────────────────────┘
         │              │
         ▼              ▼
┌─────────────────────────────────────────────────────────────────┐
│                        fact_orders                               │
├─────────────────────────────────────────────────────────────────┤
│ order_line_sk (PK), order_id, order_date_sk, ship_date_sk        │
│ customer_sk (FK), product_sk (FK), geo_sk (FK)                   │
│ sales, quantity, discount, profit, ship_mode                     │
└─────────────────────────────────────────────────────────────────┘
         │
         ▼
┌─────────────────┐
│    dim_date     │
├─────────────────┤
│ date_sk (PK)    │
│ full_date       │
│ year, quarter   │
│ month, month_name│
│ day_of_week     │
└─────────────────┘
```

### Table Descriptions

| Table | Type | Description |
|-------|------|-------------|
| `staging_superstore` | Staging | Raw import from Excel; one row per order line |
| `staging_returns` | Staging | Returns data (Order ID, Returned) when Excel has Returns sheet |
| `dim_customer` | Dimension | Customers with segment (Consumer, Corporate, Home Office) |
| `dim_product` | Dimension | Products with category and sub-category |
| `dim_geo` | Dimension | Geographic hierarchy (city, state, region) |
| `dim_date` | Dimension | Calendar dimension (generated in SQL) |
| `fact_orders` | Fact | Order line items with sales, profit, quantity, discount |

See [docs/DATA_DICTIONARY.md](docs/DATA_DICTIONARY.md) for full column reference.  
For interview prep (star vs flat, LAG vs self join, index justification): [docs/INTERVIEW_CHEATSHEET.md](docs/INTERVIEW_CHEATSHEET.md)

---

## How to Run

### Prerequisites

- Docker & Docker Compose (or local PostgreSQL 14+)
- Python 3.9+
- `psql` (PostgreSQL client)

### 1. Start PostgreSQL

```bash
docker compose up -d
```

### 2. Create Schema

```bash
psql -h localhost -U postgres -d retail -f sql/01_schema.sql
```

### 3. Load Data

Place `superstore.xls` or `superstore.xlsx` in the project root. If the Excel has a **Returns** sheet, it will be loaded automatically for Return Rate KPI. Then:

```bash
pip install -r requirements.txt
# Windows PowerShell:
$env:DATABASE_URL = "postgresql://postgres:postgres@localhost:5432/retail"
python src/load_superstore.py
```

### 4. Transform (Staging → Star Schema)

```bash
psql -h localhost -U postgres -d retail -f sql/02_transform.sql
```

### 5. Run Analyses

```bash
psql -h localhost -U postgres -d retail -f sql/03_kpi_queries.sql
psql -h localhost -U postgres -d retail -f sql/04_advanced_analysis.sql
psql -h localhost -U postgres -d retail -f sql/05_window_functions.sql
psql -h localhost -U postgres -d retail -f sql/06_business_questions.sql
```

---

## KPI Definitions

| KPI | Definition | Formula |
|-----|------------|---------|
| **Revenue** | Total sales (before returns) | `SUM(sales)` |
| **Profit** | Net profit per order line | `SUM(profit)` |
| **Margin %** | Profit as % of revenue | `100 * SUM(profit) / NULLIF(SUM(sales), 0)` |
| **Orders** | Distinct order count | `COUNT(DISTINCT order_id)` |
| **Customers** | Distinct customer count | `COUNT(DISTINCT customer_id)` |
| **AOV** | Average Order Value | `SUM(sales) / COUNT(DISTINCT order_id)` |
| **Return Rate** | % of orders returned (when Returns sheet exists) | `COUNT(returned orders) / COUNT(total orders)` |
| **Repeat Customers** | Customers with 2+ orders | `COUNT(*) WHERE order_count >= 2` |

---

## Highlighted Analyses

- **Cohort / Repeat**: Customer retention by first-purchase month; repeat purchase gap (days between orders)
- **Pareto 80/20**: Top customers contributing 80% of revenue
- **Revenue Growth**: MoM and YoY growth using LAG
- **Discount vs Profit**: Bucketed discount levels (0%, 1–10%, 11–20%, etc.) vs avg profit/margin
- **Loss-Making Products**: Products with profit < 0, ranked by loss magnitude

---

## SQL Techniques Showcased

- **CTEs**: Multi-step transformations, readability
- **Window Functions**: ROW_NUMBER, RANK, LAG, LEAD, SUM OVER
- **Rolling Metrics**: 3-month rolling revenue, running totals
- **Segmentation**: RFM-style scoring, discount buckets
- **Date Logic**: DATE_TRUNC, EXTRACT, calendar generation
- **Null Handling**: COALESCE, NULLIF
- **Performance**: EXPLAIN ANALYZE, index recommendations, query rewrites

---

## Folder Structure

```
retail-sql-analytics/
├── README.md
├── requirements.txt
├── docker-compose.yml
├── superstore.xls              # Place your Excel file here
├── docs/
│   ├── DATA_DICTIONARY.md     # Table & column reference
│   └── INTERVIEW_CHEATSHEET.md # Interview prep: star vs flat, LAG, indexes
├── src/
│   └── load_superstore.py
└── sql/
    ├── 01_schema.sql           # Schema + staging + dimensions + fact
    ├── 02_transform.sql        # ETL from staging to star model
    ├── 03_kpi_queries.sql      # Base KPIs + Return Rate
    ├── 04_advanced_analysis.sql # RFM, Pareto, loss-making, discount analysis
    ├── 05_window_functions.sql  # 12+ window function examples
    ├── 06_business_questions.sql # Q&A format
    └── 07_optimization.sql     # Advanced – Optional / Production considerations
```

---

## Production Considerations

In a production environment, this pipeline would typically be extended with:

- **Incremental loads** — Only process new/changed rows instead of full refresh
- **Orchestration** — Schedule ETL via Airflow, Prefect, or cron
- **BI integration** — Connect to Metabase, Looker, Power BI, or Tableau for dashboards
- **Data quality checks** — Row counts, null checks, referential integrity validation
- **Monitoring & alerting** — Notify on ETL failures or KPI thresholds

This project focuses on SQL and modeling; the above are documented for awareness.

---

## License

MIT
