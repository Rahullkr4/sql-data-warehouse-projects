# 🗄️ Enterprise Sales Data Warehouse

![SQL Server](https://img.shields.io/badge/SQL%20Server-Data%20Warehouse-CC2927?style=for-the-badge)
![T-SQL](https://img.shields.io/badge/T--SQL-ETL%20and%20Modeling-316192?style=for-the-badge)
![Architecture](https://img.shields.io/badge/Architecture-Bronze%20%2F%20Silver%20%2F%20Gold-8A6516?style=for-the-badge)
![MIT](https://img.shields.io/badge/License-MIT-2E8540?style=for-the-badge)

**A SQL Server portfolio project that turns raw CRM and ERP files into a sales star schema.**

## 📌 Project Overview

Customer, product, and sales records arrive in six CSV files. This project loads those files into SQL Server, standardizes and validates the data in SQL, and exposes reporting views for sales analysis. The model supports questions such as which categories drive revenue and how sales change month to month.

## 🏗️ System Architecture

![Warehouse architecture showing CRM and ERP sources flowing through Bronze, Silver, and Gold](docs/Data%20Architecture.jpg)

| Layer | What it does |
| --- | --- |
| **Bronze** | Loads the six source CSVs into staging tables using `BULK INSERT`. |
| **Silver** | Deduplicates customer records, standardizes descriptive fields and dates, and applies sales data quality rules. |
| **Gold** | Publishes `gold.fact_sales`, `gold.dim_customers`, and `gold.dim_products` as views for reporting. |

[Data flow diagram](docs/Data%20Flow%20Diagram.jpg) · [Sales star schema](docs/sales%20data%20mart.jpg) · [Data catalog](docs/Data%20Catalog.md)

## ✨ Key Features

- **Stored procedures for ETL:** Separate Bronze and Silver loads make the stages easy to inspect.
- **Dimensional model:** The sales fact view links to customer and product dimensions through surrogate keys.
- **Data quality checks:** The test scripts include checks for null or duplicate customer IDs, invalid dates, sales amounts that don’t match quantity × unit price, and dimension key integrity.

## 🔎 SQL Demo: Monthly Sales

Once the Gold views are available, this read-only query rolls sales up by month:

```sql
SELECT
    DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1) AS sales_month,
    COUNT(DISTINCT order_number) AS orders,
    SUM(quantity) AS units_sold,
    SUM(sales_amount) AS sales_revenue
FROM gold.fact_sales
WHERE order_date IS NOT NULL
GROUP BY DATEFROMPARTS(YEAR(order_date), MONTH(order_date), 1)
ORDER BY sales_month;
```

## 🛠️ Tech Stack

| Tool | Role |
| --- | --- |
| **SQL Server** | Database, schema, loads, and reporting views |
| **T-SQL** | Stored procedures, transformations, and checks |
| **CSV** | CRM and ERP source extracts |
| **draw.io** | Architecture, data flow, and dimensional model diagrams |

## ⚙️ Run Locally

Use a **disposable SQL Server instance** and SSMS or another SQL client. The [database initialization script](scripts/int_database.sql) **drops and recreates `DataWarehouse` if it already exists**. Do not run it against a database you need to keep.

1. Copy the six CSVs from [`datasets/`](datasets/) to a folder readable by the SQL Server service. The Bronze loader expects `/var/opt/mssql/data/` by default; adjust its paths for your environment.
2. Initialize the database with [`scripts/int_database.sql`](scripts/int_database.sql). Run the [Bronze DDL](scripts/bronze/ddl_bronze.sql) and [Bronze procedure script](scripts/bronze/proc_load_bronze.sql), then execute `EXEC bronze.load_bronze;`.
3. Run the [Silver DDL](scripts/Silver/ddl.silver.sql) and [Silver procedure script](scripts/Silver/proc_load_silver.sql), then execute `EXEC silver.load_silver;`.
4. Create the three reporting views with [`scripts/Gold/ddl.gold.sql`](scripts/Gold/ddl.gold.sql). Try the monthly sales query above.

**Validation note:** Run individual complete checks from [`tests/`](tests/) when exploring the project. The last statement in each quality-check file is incomplete on this branch, so don’t execute either file as a single batch.

## 📂 Project Structure

```text
sql-data-warehouse-projects/
├── datasets/       # Raw CRM and ERP CSV files
├── docs/           # Architecture, sales model, and data catalog
├── scripts/
│   ├── bronze/     # Staging tables and CSV ingestion
│   ├── Silver/     # Cleaned tables and transformation procedure
│   ├── Gold/       # Sales fact and dimension views
│   └── int_database.sql
├── tests/          # SQL data quality checks
└── LICENSE         # MIT license
```

## 👨‍💻 Project Attribution

Portfolio project by **[Rahul Kumar Lohra](https://github.com/Rahullkr4)**. See the [MIT license](LICENSE).
