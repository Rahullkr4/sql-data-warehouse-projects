# 🗄️ Enterprise Sales Data Warehouse

![SQL Server](https://img.shields.io/badge/SQL%20Server-Data%20Warehouse-CC2927?style=for-the-badge)
![T-SQL](https://img.shields.io/badge/T--SQL-ETL%20and%20Modeling-316192?style=for-the-badge)
![Architecture](https://img.shields.io/badge/Architecture-Bronze%20%2F%20Silver%20%2F%20Gold-8A6516?style=for-the-badge)
![BigQuery](https://img.shields.io/badge/Google%20Cloud-BigQuery-4285F4?style=for-the-badge)
![Airflow](https://img.shields.io/badge/Apache%20Airflow-Orchestration-017CEE?style=for-the-badge)
![MIT](https://img.shields.io/badge/License-MIT-2E8540?style=for-the-badge)

**An end-to-end sales data warehouse, originally built with SQL Server, extended to Google Cloud BigQuery, and orchestrated locally with Apache Airflow.**

## Project evolution

I initially developed this project locally using SQL Server and T-SQL to learn ETL, data quality, dimensional modeling, and the Bronze–Silver–Gold architecture. After completing the original warehouse, I extended the same project to GCP to explore cloud-based data engineering with BigQuery and GoogleSQL. Both implementations are preserved in this repository.

| | Phase 1 — Original warehouse | Phase 2 — Cloud enhancement |
| --- | --- | --- |
| Platform | Microsoft SQL Server | Google Cloud BigQuery Sandbox |
| SQL dialect | T-SQL | GoogleSQL |
| Ingestion | CSV files using `BULK INSERT` | Batch CSV loads into BigQuery |
| Transformation | Stored procedures | GoogleSQL transformation scripts |
| Modeling | Fact and dimension views | BigQuery fact and dimension views |
| Reporting | SQL-based sales analysis | Google Sheets snapshot and Data Studio dashboard |

## Phase 1 — SQL Server implementation

### 📌 Project Overview

Customer, product, and sales records arrive in six CSV files. This project loads those files into SQL Server, standardizes and validates the data in SQL, and exposes reporting views for sales analysis. The model supports questions such as which categories drive revenue and how sales change month to month.

### 🏗️ System Architecture

![Warehouse architecture showing CRM and ERP sources flowing through Bronze, Silver, and Gold](docs/Data%20Architecture.jpg)

| Layer | What it does |
| --- | --- |
| **Bronze** | Loads the six source CSVs into staging tables using `BULK INSERT`. |
| **Silver** | Deduplicates customer records, standardizes descriptive fields and dates, and applies sales data quality rules. |
| **Gold** | Publishes `gold.fact_sales`, `gold.dim_customers`, and `gold.dim_products` as views for reporting. |

[Data flow diagram](docs/Data%20Flow%20Diagram.jpg) · [Sales star schema](docs/sales%20data%20mart.jpg) · [Data catalog](docs/Data%20Catalog.md)

### ✨ Key Features

- **Stored procedures for ETL:** Separate Bronze and Silver loads make the stages easy to inspect.
- **Dimensional model:** The sales fact view links to customer and product dimensions through surrogate keys.
- **Data quality checks:** The test scripts include checks for null or duplicate customer IDs, invalid dates, sales amounts that don’t match quantity × unit price, and dimension key integrity.

### 🔎 SQL Demo: Monthly Sales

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

### 🛠️ Tech Stack

| Tool | Role |
| --- | --- |
| **SQL Server** | Database, schema, loads, and reporting views |
| **T-SQL** | Stored procedures, transformations, and checks |
| **CSV** | CRM and ERP source extracts |
| **draw.io** | Architecture, data flow, and dimensional model diagrams |

### ⚙️ Run Locally

Use a **disposable SQL Server instance** and SSMS or another SQL client. The [database initialization script](scripts/int_database.sql) **drops and recreates `DataWarehouse` if it already exists**. Do not run it against a database you need to keep.

1. Copy the six CSVs from [`datasets/`](datasets/) to a folder readable by the SQL Server service. The Bronze loader expects `/var/opt/mssql/data/` by default; adjust its paths for your environment.
2. Initialize the database with [`scripts/int_database.sql`](scripts/int_database.sql). Run the [Bronze DDL](scripts/bronze/ddl_bronze.sql) and [Bronze procedure script](scripts/bronze/proc_load_bronze.sql), then execute `EXEC bronze.load_bronze;`.
3. Run the [Silver DDL](scripts/Silver/ddl.silver.sql) and [Silver procedure script](scripts/Silver/proc_load_silver.sql), then execute `EXEC silver.load_silver;`.
4. Create the three reporting views with [`scripts/Gold/ddl.gold.sql`](scripts/Gold/ddl.gold.sql). Try the monthly sales query above.

**Validation note:** Run individual complete checks from [`tests/`](tests/) when exploring the project. The last statement in each quality-check file is incomplete on this branch, so don’t execute either file as a single batch.

### 📂 Project Structure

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
├── bigquery/       # GCP migration, SQL scripts, runner, and checks
└── LICENSE         # MIT license
```

## Phase 2 — GCP enhancement with BigQuery

The cloud implementation extends the original warehouse rather than replacing it. It migrates the same six CRM and ERP CSV files and the existing Bronze–Silver–Gold model to BigQuery, converts the transformations from T-SQL to GoogleSQL, and adds a reproducible manual refresh, validation queries, and visual reporting.

### What's new in the cloud version

- Six raw Bronze tables, six cleaned Silver tables, and three Gold reporting views.
- GoogleSQL transformations for customer deduplication, date standardization, and sales data quality.
- An ETL pipeline in BigQuery Studio with three connected stages: Bronze source validation, Silver cleaning and standardization, and Gold publishing and verification.
- A saved Data Canvas with Gold-layer row-count checks (query completed successfully).
- A saved Data Preparation recipe for Bronze sales data with safe date conversion and a separate demo output destination. This recipe has not been executed or scheduled.
- Sales reporting via a Google Sheets snapshot and Data Studio dashboard.
- The live project remains in BigQuery Sandbox with no billing account. Some optional services, including the BigQuery Unified API, require billing and are not enabled.

### Sales analytics results

The reporting snapshot covers December 2010 through January 2014.

| Revenue | Distinct orders | Customers who ordered | Units sold |
| ---: | ---: | ---: | ---: |
| 29,356,250 | 27,659 | 18,484 | 60,423 |

Bikes generated **28,316,272** in revenue, or **96.5%** of sales. The United States led Australia by **102,155**. The first and last calendar years have partial coverage, so their totals are unsuitable for full-year comparisons.

### Sales dashboard

![Sales KPIs, monthly revenue and product category mix](https://github.com/user-attachments/assets/a084eb0a-6b83-4687-8a9f-41ba590fbb15)

![Revenue by country and the ten leading products](https://github.com/user-attachments/assets/b5c9315f-b461-41d6-904a-e1688d464884)

Four scorecards summarize the business. A monthly revenue line shows the trend, a donut shows category share, and ranked bars compare markets and the ten highest-revenue products. The dashboard uses a Google Sheets snapshot so it can operate without a billing-enabled BigQuery connector.

### GCP architecture

<img width="620" alt="CRM and ERP to BigQuery Bronze, Silver and Gold, then Google Sheets and Data Studio" src="https://github.com/user-attachments/assets/13a02f14-f9ec-461c-bdf0-5e8e33c007a0">

[SQL Server architecture](docs/Data%20Architecture.jpg) · [SQL Server implementation](scripts/) · [Source data](datasets/) · [Original checks](tests/)

| Layer | Design decision | Result |
| --- | --- | --- |
| Bronze | Preserve source values as strings for diagnosis and replay | Six tables with 116,294 records |
| Silver | Retain the newest customer record per ID, normalize ERP identifiers, derive product validity ranges with LEAD and correct sales arithmetic | Six typed tables |
| Gold | Join sales lines to customer profiles and the current product catalog | Two dimensions and one fact view |

The fact grain is one sales line. Several lines can belong to an order, so order counts use `COUNT(DISTINCT order_number)`. The current product view excludes historical versions. Row-number keys can change on rebuild and should stay within the same warehouse snapshot.

### Inspect the pipeline in BigQuery

With an existing deployment, select the warehouse project and run [pipeline.sql](bigquery/pipeline.sql) in BigQuery Studio. The read-only query returns stage counts and reconciles Gold orders, units and revenue. It shows the current warehouse state. The original manual load remains available; see Phase 3 for the later Airflow orchestration.

![BigQuery pipeline results showing six source files, 116,284 Silver records and Gold outputs](https://github.com/user-attachments/assets/e2c2dafc-efa3-4555-a155-9ff4cee67e13)

Bronze contains 116,294 rows. Silver retains 116,284 after customer cleanup. The sales line count stays at 60,398 through the dimension joins.

### Reproduce the cloud warehouse

The steps below use the [Bash runner](bigquery/run.sh) and the combined [GoogleSQL build](bigquery/warehouse.sql). The [Python migration guide](bigquery/README.md) documents the alternative workflow. Choose one loader per refresh.

Use Bash in Cloud Shell with a Sandbox project in the US location. Verify the target project before running. The script replaces six Bronze tables, six Silver tables and three Gold views. Use an empty project if those names are already in use. The refresh runs sequentially and can leave partial results if interrupted.

```bash
git clone https://github.com/Rahullkr4/sql-data-warehouse-projects.git
cd sql-data-warehouse-projects
bash bigquery/run.sh YOUR_SANDBOX_PROJECT_ID
```

1. [run.sh](bigquery/run.sh) creates the schemas and batch-loads the six files. Each runner query job has a 1 GB maximum bytes billed setting.
2. [warehouse.sql](bigquery/warehouse.sql) rebuilds Silver tables and Gold views using GoogleSQL.
3. [checks.sql](bigquery/checks.sql) reports reconciliation and quality metrics. Review the output against the results below.
4. [dashboard.sql](bigquery/dashboard.sql) returns independent aggregate groups for manual export. Use the All row for KPIs. Sort dated months chronologically, keep undated amounts in totals and use separate label and revenue column pairs for each chart. Global filtering across these unrelated groups would misstate revenue.

### BigQuery validation

The reference run used source revision [9e649d5](https://github.com/Rahullkr4/sql-data-warehouse-projects/tree/9e649d5). Results are a snapshot of that run.

| Check | Observed |
| --- | ---: |
| CRM customers, products and sales lines | 18,494 / 397 / 60,398 |
| ERP profiles, locations and categories | 18,484 / 18,484 / 37 |
| Gold customers and current products | 18,484 / 295 |
| Sales lines after dimension joins | 60,398 |
| Duplicate customer IDs or current product numbers | 0 |
| Unmatched sales lines | 0 |
| Invalid amounts or reversed dates | 0 |
| Missing order dates | 19 |

The raw order dates contained 17 zeros and two short values, `32154` and `5489`. Silver converts these to NULL. The affected lines contribute **4,992** to overall revenue. Dated revenue is **29,351,258**. Assigning those lines to a month would distort the trend.

The Sandbox deployment is rebuildable from the files in this repository. The dashboard snapshot must be refreshed separately when the source files change.

## Phase 3 — Apache Airflow orchestration

The BigQuery warehouse was extended with a locally hosted Apache Airflow 3.4.1 DAG (`enterprise_sales`) to orchestrate the refresh as four dependent tasks. The existing GoogleSQL warehouse and manual refresh remain available as alternatives.

```mermaid
flowchart LR
    B["Bronze: prepare sources"] --> S["Silver: clean and standardize"] --> G["Gold: publish"] --> Q["Data quality checks"]
```

| Task | Responsibility | Verified status | Successful attempt duration |
| --- | --- | --- | ---: |
| `bronze_prepare_sources` | Prepare the source data | Success | 1m 4s |
| `silver_clean_and_standardize` | Clean and standardize | Success | 19.7s |
| `gold_publish` | Publish the reporting layer | Success | 22.4s |
| `quality_checks` | Validate the warehouse | Success | 23.1s |

**Verified execution — 22 December 2026 (IST):** The manual DAG run completed successfully with all four tasks passing. The elapsed run time was 32m 49s, including troubleshooting and automatic retries; the successful task durations above are not the full elapsed run time.

The DAG uses Airflow's TaskFlow API, sequential task dependencies, a configured schedule, disabled catchup, bounded concurrency, two retries, a three-minute retry delay, and a 20-minute task execution timeout.

### Operational troubleshooting

During testing, Airflow's worker could not locate the DAG because its configured DAG folder differed from the project directory. The DAG folder mapping was corrected, allowing the worker to retry Gold and complete the downstream quality checks without rerunning the already successful Bronze and Silver tasks. This demonstrated task-level recovery and monitoring through the Airflow UI.

**Deployment note:** This is a documented local Airflow execution, not a hosted Airflow service. The Airflow-specific local runner and configuration are not included in this documentation update. The existing [BigQuery scripts and manual runner](bigquery/) remain reproducible from the repository.

## 👨‍💻 Project Attribution

Portfolio project by **[Rahul Kumar Lohra](https://github.com/Rahullkr4)**. See the [MIT license](LICENSE).
