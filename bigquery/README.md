# BigQuery Sandbox migration

This is a port of the existing SQL Server project, not a replacement for it.

## Run from Google Cloud Shell

Select your **existing Sandbox project** in the Google Cloud Console. Open Cloud Shell and check that `gcloud config get-value project` is that project's ID. Then run:

```bash
git clone --branch bigquery-sandbox-migration https://github.com/Rahullkr4/sql-data-warehouse-projects.git bigquery-warehouse
cd bigquery-warehouse
python3 bigquery/migrate.py --project "$(gcloud config get-value project)"
```

The script refuses to proceed unless it verifies that Cloud Billing is disabled; it never links or enables billing or uses Cloud Storage. If Cloud Shell itself is unavailable, the same script can run in a locally authenticated Google Cloud CLI installation. If existing warehouse datasets use a location, that location is reused; otherwise US is chosen. To override when no warehouse datasets exist, supply `--location REGION`. Existing target objects cause a preflight stop; only pass `--replace` after you personally confirm that refreshing those exact objects is intended.

## Architecture

* **bronze**: six CSVs, strict local header/width checks, explicit raw STRING schema and local-file batch load jobs; source row count verified after load.
* **silver**: six typed, cleaned tables using GoogleSQL `CREATE TABLE AS SELECT` (instead of DML), customer deduplication, code mapping, safe date parsing, product history, ERP normalization and sales corrections.
* **gold**: dimension and fact views using the original star schema. Natural-key deduplication in dimension joins prevents fan-out; current products only, as in the original. Surrogate keys are generated from the current snapshot.
* **tests**: structural and advisory data quality queries, table counts, and a monthly sales report. Problems are reported, not concealed by dropping sales rows.

## Notes on conversion

Raw CSV columns deliberately remain strings in Bronze; Silver uses SAFE_CAST / SAFE.PARSE_DATE. Sales money uses NUMERIC rather than SQL Server INT so derived prices can preserve decimals. Invalid prices are recovered from positive sales/quantity where possible, otherwise from the absolute negative price; remaining anomalies are flagged. ERP lookup duplicates are resolved with deterministic ordering in Gold. The code uses a full refresh rather than incremental updates or stored procedure DML. No streaming, transfer service, paid reservations, or GCS buckets are involved.

Google's Sandbox quotas include 10 GiB lifetime storage, 1 TiB processed per month, and 60-day expiration. The script checks source size and caps each query at 512 MiB billed. BigQuery enforces cumulative quota; repeated refreshes consume storage, so avoid unnecessary re-runs. The new datasets have a 60-day default expiration. See https://cloud.google.com/bigquery/docs/sandbox for current restrictions.

## Files

- migrate.py: runner, guardrails, local loads, row counts and query orchestration
- silver.sql: GoogleSQL table transformations
- gold.sql: star schema views
- quality_checks.sql: 15 quality checks (structural failures stop the pipeline; advisory issues are visible)
- monthly_sales.sql: sample report
- test_migrate.py: offline runner tests with mocked CLI calls, not cloud execution

The SQL files use the placeholder `@PROJECT@`; migrate.py replaces it with the validated project ID. The offline tests can be run using `python3 bigquery/test_migrate.py`. Actual GoogleSQL execution and source-data validation require the signed-in BigQuery Sandbox account.
