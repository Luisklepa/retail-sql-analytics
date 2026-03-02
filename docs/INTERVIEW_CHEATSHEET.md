# Interview Cheatsheet

**Purpose:** Prepare clear, concise answers for technical interview questions. The repo demonstrates the code; this doc helps you explain it under pressure.

---

## 1. Star Schema vs Flat Table

**Question:** *"Why did you use a star schema instead of one flat table?"*

**Answer:**

- **Flat table:** One denormalized table with all columns (customer_name, product_name, region, etc.) repeated on every row. Simple to query, but:
  - Data duplication → storage bloat, update anomalies
  - Hard to maintain (e.g. rename a customer in one place)
  - Queries can be slower on large datasets

- **Star schema:** Fact table (transactions) + dimension tables (customer, product, geo, date). Benefits:
  - **Single source of truth** — customer attributes live in one place
  - **Faster aggregations** — smaller dimension tables, cleaner joins
  - **Easier to extend** — add new attributes to dims without touching the fact
  - **BI-friendly** — tools like Power BI and Tableau are built for star schemas

- **When to use flat:** Ad-hoc analysis, small datasets, one-off reports. When to use star: reporting, dashboards, recurring analytics.

---

## 2. LAG vs Self Join

**Question:** *"Why did you use LAG instead of a self join for MoM growth?"*

**Answer:**

- **Self join approach:** Join the monthly revenue table to itself on `month = previous_month`. Requires generating the "previous month" value and joining. More verbose, more error-prone (off-by-one, duplicate handling).

- **LAG approach:** `LAG(revenue) OVER (ORDER BY month_start)` gives the previous row's value directly. No join, no extra table scan.

- **Trade-offs:**
  - LAG: Cleaner, reads the table once, easier to maintain. Standard for period-over-period comparisons.
  - Self join: More flexible if you need non-adjacent rows (e.g. same month last year). For MoM, LAG is the right tool.

---

## 3. Window Function — Defense

**Question:** *"Walk me through this window function."*

**Example (MoM growth):**

```sql
LAG(revenue) OVER (ORDER BY month_start) AS prev_month_revenue
```

**Answer:**

- **LAG:** Returns the value from the previous row in the ordered set.
- **OVER (ORDER BY month_start):** Defines the window — rows ordered by month.
- **Result:** Each row gets the revenue from the previous month. First row gets NULL (no previous).
- **Usage:** Compare current period to previous period without a self join.

**Another example (Pareto):**

```sql
SUM(revenue) OVER (ORDER BY revenue DESC) AS running_total
```

- **SUM OVER:** Running/cumulative sum.
- **ORDER BY revenue DESC:** We process from highest to lowest revenue.
- **Result:** Each row gets the cumulative revenue so far. Used to find "top 20% of customers contributing 80% of revenue."

---

## 4. Index Justification

**Question:** *"Why did you create these indexes?"*

**Answer:**

- **`idx_fact_orders_order_date_sk`:** Most queries filter or group by date (revenue by month, trends). Without it, PostgreSQL does a full table scan. With it, range scans on date are cheap.

- **`idx_fact_orders_customer_sk`:** Customer-level analysis (RFM, Pareto, repeat customers) joins on customer_sk. Index speeds up the join and aggregations.

- **`idx_fact_orders_order_date_customer`:** Composite for queries that filter by date *and* customer (e.g. "orders per customer in Q4"). Covers both dimensions in one index.

- **Trade-off:** Indexes speed up reads but slow down writes (INSERT/UPDATE). For a fact table that's mostly read (analytics), the trade-off is worth it.

---

## 5. Trade-offs

**Question:** *"What trade-offs did you consider?"*

**A. Staging vs direct load**

- **Staging (VARCHAR):** Flexible for messy Excel (dates, numbers as text). Easy to inspect raw data before transform.
- **Direct load (typed):** Cleaner but fails on bad data. Chose staging for robustness.

**B. Surrogate keys (customer_sk) vs natural keys (customer_id)**

- **Surrogate:** Stable, small, integer. Good for joins and performance.
- **Natural:** Human-readable but can change (e.g. ID format). Chose surrogate for fact table; keep natural in dim for lookup.

**C. Full refresh vs incremental**

- **Full refresh:** Simple, idempotent. Truncate and reload. Good for small datasets.
- **Incremental:** Complex (need watermark, dedups) but faster for large data. Chose full refresh for this project size.

---

## Quick Reference

| Topic | One-liner |
|-------|-----------|
| Star vs flat | Star = single source of truth, BI-friendly; flat = simple for ad-hoc. |
| LAG vs self join | LAG = one pass, no join; self join = more flexible for non-adjacent rows. |
| Why indexes? | Speed up reads (date, customer filters); cost writes. |
| Staging? | VARCHAR for flexibility; transform in SQL. |
