#!/usr/bin/env bash
# Full refresh. Run only after reviewing the replacement scope in README.md.
set -euo pipefail
cd "$(dirname "$0")/.."
project=${1:?Pass the target Sandbox project ID}
bq_us() { bq --project_id="$project" --location=US --quiet "$@"; }
query() { bq_us query --use_legacy_sql=false --maximum_bytes_billed=1000000000 "$@"; }

files=(Source_crm/{cust_info,prd_info,sales_details}.csv sources_erp/{CUST_AZ12,LOC_A101,PX_CAT_G1V2}.csv)
for file in "${files[@]}"; do
  test -s "datasets/$file" || { echo "Missing datasets/$file" >&2; exit 1; }
done
for layer in bronze silver gold; do
  query "CREATE SCHEMA IF NOT EXISTS $layer OPTIONS(location='US')"
done
for file in "${files[@]}"; do
  name=$(basename "$file" .csv)
  case "$file" in
    Source_crm/*) table="crm_$name" ;;
    sources_erp/*) table="erp_${name,,}" ;;
  esac
  schema=$(head -1 "datasets/$file" | tr -d '\r' | tr A-Z a-z | sed -E 's/([^,]+)/\1:STRING/g')
  bq_us load --source_format=CSV --skip_leading_rows=1 --replace "bronze.$table" "datasets/$file" "$schema"
done
query < bigquery/warehouse.sql
query < bigquery/checks.sql
query < bigquery/pipeline.sql
