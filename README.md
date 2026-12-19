# Enterprise sales data warehouse

**SQL Server · BigQuery Sandbox · GoogleSQL · Google Sheets · Data Studio**

I extended a SQL Server warehouse to BigQuery to answer a sales question across two systems. Which products and markets generate the most revenue, and how does revenue change over time? Six CRM and ERP files feed a star schema and a sales dashboard covering December 2010 through January 2014.

| Revenue | Distinct orders | Customers who ordered | Units sold |
| ---: | ---: | ---: | ---: |
| 29,356,250 | 27,659 | 18,484 | 60,423 |

Bikes generated **28,316,272** in revenue, or **96.5%** of sales. The United States led Australia by **102,155**. The first and last calendar years have partial coverage, so their totals are unsuitable for full-year comparisons.

## Sales dashboard

![Sales KPIs, monthly revenue and product category mix](https://github.com/user-attachments/assets/a084eb0a-6b83-4687-8a9f-41ba590fbb15)

![Revenue by country and the ten leading products](https://github.com/user-attachments/assets/b5c9315f-b461-41d6-904a-e1688d464884)

Four scorecards summarize the business. A monthly revenue line shows the trend, a donut shows category share, and ranked bars compare markets and the ten highest-revenue products. The dashboard uses a Google Sheets snapshot so it can operate without a billing-enabled BigQuery connector.

## Architecture

<img width="620" alt="CRM and ERP to BigQuery Bronze, Silver and Gold, then Google Sheets and Data Studio" src="https://github.com/user-attachments/assets/13a02f14-f9ec-461c-bdf0-5e8e33c007a0">

[SQL Server architecture](docs/Data%20Architecture.jpg) · [SQL Server implementation](scripts/) · [Source data](datasets/) · [Original checks](tests/)

| Layer | Design decision | Result |
| --- | --- | --- |
| Bronze | Preserve source values as strings for diagnosis and replay | Six tables with 116,294 records |
| Silver | Retain the newest customer record per ID, normalize ERP identifiers, derive product validity ranges with LEAD and correct sales arithmetic | Six typed tables |
| Gold | Join sales lines to customer profiles and the current product catalog | Two dimensions and one fact view |

The fact grain is one sales line. Several lines can belong to an order, so order counts use `COUNT(DISTINCT order_number)`. The current product view excludes historical versions. Row-number keys can change on rebuild and should stay within the same warehouse snapshot.

## Inspect the pipeline in BigQuery

With an existing deployment, select the warehouse project and run [pipeline.sql](bigquery/pipeline.sql) in BigQuery Studio. The read-only query returns stage counts and reconciles Gold orders, units and revenue. It shows the current warehouse state. The load runs manually.

![BigQuery pipeline results showing six source files, 116,284 Silver records and Gold outputs](https://github.com/user-attachments/assets/e2c2dafc-efa3-4555-a155-9ff4cee67e13)

Bronze contains 116,294 rows. Silver retains 116,284 after customer cleanup. The sales line count stays at 60,398 through the dimension joins.

## Reproduce the warehouse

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

## BigQuery validation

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

## SQL Server implementation

### Monthly sales in T-SQL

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

### SQL Server tools

| Tool | Role |
| --- | --- |
| **SQL Server** | Database, schema, loads, and reporting views |
| **T-SQL** | Stored procedures, transformations, and checks |
| **CSV** | CRM and ERP source extracts |
| **draw.io** | Architecture, data flow, and dimensional model diagrams |

### Run locally

Use a **disposable SQL Server instance** and SSMS or another SQL client. The [database initialization script](scripts/int_database.sql) **drops and recreates `DataWarehouse` if it already exists**. Do not run it against a database you need to keep.

1. Copy the six CSVs from [`datasets/`](datasets/) to a folder readable by the SQL Server service. The Bronze loader expects `/var/opt/mssql/data/` by default; adjust its paths for your environment.
2. Initialize the database with [`scripts/int_database.sql`](scripts/int_database.sql). Run the [Bronze DDL](scripts/bronze/ddl_bronze.sql) and [Bronze procedure script](scripts/bronze/proc_load_bronze.sql), then execute `EXEC bronze.load_bronze;`.
3. Run the [Silver DDL](scripts/Silver/ddl.silver.sql) and [Silver procedure script](scripts/Silver/proc_load_silver.sql), then execute `EXEC silver.load_silver;`.
4. Create the three reporting views with [`scripts/Gold/ddl.gold.sql`](scripts/Gold/ddl.gold.sql). Try the monthly sales query above.

**Validation note:** Run individual complete checks from [`tests/`](tests/) when exploring the project. The last statement in each quality-check file is incomplete on this branch, so don’t execute either file as a single batch.


## Author and license

Portfolio project by **[Rahul Kumar Lohra](https://github.com/Rahullkr4)**. See the [MIT license](LICENSE).
