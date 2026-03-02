# Data Dictionary

Reference for tables and columns in the `retail` schema.

---

## staging_superstore

Raw import from Excel (Orders sheet). All columns stored as VARCHAR for flexible ingestion.

| Column       | Type      | Description                    | Example        |
|--------------|-----------|--------------------------------|----------------|
| row_id       | VARCHAR   | Excel row identifier           | 1              |
| order_id     | VARCHAR   | Unique order ID                | CA-2016-152156 |
| order_date   | VARCHAR   | Order date (YYYY-MM-DD)        | 2016-11-08     |
| ship_date    | VARCHAR   | Ship date                      | 2016-11-11     |
| ship_mode    | VARCHAR   | Delivery mode                  | Standard Class |
| customer_id  | VARCHAR   | Customer identifier            | CG-12520       |
| customer_name| VARCHAR   | Customer full name             | Claire Gute    |
| segment      | VARCHAR   | Consumer / Corporate / Home Office | Consumer  |
| country      | VARCHAR   | Country                        | United States  |
| city         | VARCHAR   | City                           | Henderson      |
| state        | VARCHAR   | State                          | Kentucky       |
| postal_code  | VARCHAR   | ZIP / postal code              | 42420          |
| region       | VARCHAR   | North / East / South / West   | South          |
| product_id   | VARCHAR   | Product identifier             | FUR-BO-10001798|
| category     | VARCHAR   | Product category               | Furniture      |
| sub_category | VARCHAR   | Product sub-category           | Bookcases      |
| product_name | VARCHAR   | Product description            | Bush Bookcase  |
| sales        | VARCHAR   | Line sales amount              | 261.96         |
| quantity     | VARCHAR   | Units sold                     | 2              |
| discount     | VARCHAR   | Discount (0–1)                 | 0.00           |
| profit       | VARCHAR   | Line profit                    | 41.92          |
| loaded_at    | TIMESTAMP | ETL load timestamp             | 2024-01-15 10:30 |

---

## staging_returns

Returns data when Excel has a Returns sheet. One row per returned order.

| Column    | Type      | Description              | Example   |
|-----------|-----------|--------------------------|-----------|
| order_id  | VARCHAR   | Order ID                 | CA-2016-152156 |
| returned  | VARCHAR   | Yes / No                 | Yes       |
| loaded_at | TIMESTAMP | ETL load timestamp       | 2024-01-15 10:30 |

---

## dim_customer

Customer dimension. One row per unique customer.

| Column       | Type      | Description                    | Example        |
|--------------|-----------|--------------------------------|----------------|
| customer_sk  | SERIAL    | Surrogate key (PK)             | 1              |
| customer_id  | VARCHAR   | Business key (unique)          | CG-12520       |
| customer_name| VARCHAR   | Full name                      | Claire Gute    |
| segment      | VARCHAR   | Consumer / Corporate / Home Office | Consumer  |

---

## dim_product

Product dimension. One row per unique product.

| Column      | Type    | Description         | Example              |
|-------------|---------|---------------------|----------------------|
| product_sk  | SERIAL  | Surrogate key (PK)  | 1                    |
| product_id  | VARCHAR | Business key (unique)| FUR-BO-10001798     |
| product_name| VARCHAR | Product name        | Bush Bookcase        |
| category    | VARCHAR | Furniture / Office Supplies / Technology | Furniture |
| sub_category| VARCHAR | Sub-category        | Bookcases            |

---

## dim_geo

Geography dimension. One row per unique (city, state, postal_code).

| Column     | Type    | Description        | Example        |
|------------|---------|--------------------|----------------|
| geo_sk     | SERIAL  | Surrogate key (PK) | 1              |
| city       | VARCHAR | City               | Henderson      |
| state      | VARCHAR | State              | Kentucky       |
| region     | VARCHAR | North / East / South / West | South |
| postal_code| VARCHAR | ZIP code           | 42420          |
| country    | VARCHAR | Country            | United States  |

---

## dim_date

Calendar dimension. One row per date in the analysis range.

| Column         | Type     | Description           | Example   |
|----------------|----------|-----------------------|-----------|
| date_sk        | SERIAL   | Surrogate key (PK)    | 1         |
| full_date      | DATE     | Calendar date         | 2016-01-01|
| year           | SMALLINT | Year                  | 2016      |
| quarter        | SMALLINT | Quarter (1–4)          | 1         |
| month          | SMALLINT | Month (1–12)          | 1         |
| month_name     | VARCHAR  | Month name            | January   |
| day_of_week    | SMALLINT | Day of week (0–6)     | 5         |
| day_of_week_name| VARCHAR | Day name              | Fri       |
| is_weekend     | BOOLEAN  | Weekend flag          | false     |

---

## fact_orders

Fact table. One row per order line (item).

| Column       | Type     | Description              | Example   |
|--------------|----------|--------------------------|-----------|
| order_line_sk| SERIAL   | Surrogate key (PK)       | 1         |
| order_id     | VARCHAR  | Order ID                 | CA-2016-152156 |
| order_date_sk| INT     | FK → dim_date            | 42        |
| ship_date_sk | INT      | FK → dim_date            | 45        |
| customer_sk  | INT      | FK → dim_customer        | 123       |
| product_sk   | INT      | FK → dim_product         | 456       |
| geo_sk       | INT      | FK → dim_geo             | 78        |
| ship_mode    | VARCHAR  | Ship mode                | Standard Class |
| sales        | NUMERIC  | Line sales ($)           | 261.96    |
| quantity     | INT      | Units                    | 2         |
| discount     | NUMERIC  | Discount (0–1)          | 0.00      |
| profit       | NUMERIC  | Line profit ($)         | 41.92     |
