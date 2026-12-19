#!/usr/bin/env python3
"""Deploy the repository's warehouse to an existing, unbilled BigQuery project.

Run from Google Cloud Shell: python3 bigquery/migrate.py --project PROJECT_ID
Only use --replace to intentionally refresh these exact warehouse objects.
"""
import argparse
import csv
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
MAX_BYTES_BILLED = 512 * 1024 * 1024
SOURCES = {
    "crm_cust_info": ("datasets/Source_crm/cust_info.csv", "cst_id,cst_key,cst_firstname,cst_lastname,cst_marital_status,cst_gndr,cst_create_date"),
    "crm_prd_info": ("datasets/Source_crm/prd_info.csv", "prd_id,prd_key,prd_nm,prd_cost,prd_line,prd_start_dt,prd_end_dt"),
    "crm_sales_details": ("datasets/Source_crm/sales_details.csv", "sls_ord_num,sls_prd_key,sls_cust_id,sls_order_dt,sls_ship_dt,sls_due_dt,sls_sales,sls_quantity,sls_price"),
    "erp_cust_az12": ("datasets/sources_erp/CUST_AZ12.csv", "cid,bdate,gen"),
    "erp_loc_a101": ("datasets/sources_erp/LOC_A101.csv", "cid,cntry"),
    "erp_px_cat_g1v2": ("datasets/sources_erp/PX_CAT_G1V2.csv", "id,cat,subcat,maintenance"),
}
LAYERS = {"bronze": tuple(SOURCES), "silver": tuple(SOURCES),
          "gold": ("dim_customers", "dim_products", "fact_sales")}

def run(command):
    proc = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, check=False)
    if proc.returncode:
        raise RuntimeError(f"{command[0]} exited {proc.returncode}: {proc.stderr.strip() or proc.stdout.strip()}")
    return proc.stdout.strip()

def parse_json(output):
    return json.loads(output) if output else []

def validate_sources():
    counts = {}
    total_bytes = 0
    for table, (path, columns) in SOURCES.items():
        file = ROOT / path
        expected = columns.split(",")
        total_bytes += file.stat().st_size
        with file.open(encoding="utf-8-sig", newline="") as source:
            reader = csv.reader(source, strict=True)
            header = [name.strip().lower() for name in next(reader)]
            if header != expected:
                raise ValueError(f"{path}: expected {expected}, received {header}")
            n = 0
            for row in reader:
                if len(row) != len(expected):
                    raise ValueError(f"{path} line {reader.line_num}: expected {len(expected)} columns, received {len(row)}")
                n += 1
            if not n:
                raise ValueError(f"{path} is empty")
            counts[table] = n
    # Conservative cap on the total raw source size; actual warehouse size and
    # cumulative Sandbox storage usage are enforced by BigQuery.
    if total_bytes > 100 * 1024 * 1024:
        raise ValueError("Raw data exceeds migration safety threshold (100 MiB).")
    return counts, total_bytes

def select_sql(filename, project):
    return (HERE / filename).read_text(encoding="utf-8").replace("@PROJECT@", project)

def statements(filename, project):
    # These files are simple independent DDL statements, with no semicolons in
    # strings or comments; never split arbitrary procedural SQL this way.
    return [statement.strip() for statement in select_sql(filename, project).split(";") if statement.strip()]

def deploy(project, location_override=None, replace=False):
    if not re.fullmatch(r"[a-z][a-z0-9-]{4,28}[a-z0-9]", project):
        raise ValueError("Provide a Google Cloud project ID, not its display name.")
    for binary in ("gcloud", "bq"):
        if not shutil.which(binary):
            raise RuntimeError(f"{binary} is unavailable; use Google Cloud Shell.")
    # Fail closed: no writes or query jobs if a billing-disabled project cannot
    # be verified. No command in this script links or enables billing.
    billing = parse_json(run(["gcloud", "billing", "projects", "describe", project,
                              "--format=json", "--quiet"]))
    if not isinstance(billing, dict) or billing.get("billingEnabled") is not False:
        raise RuntimeError("Project is not verified to have billing disabled; stopping before migration.")
    print("✓ Billing disabled; using BigQuery Sandbox.", flush=True)
    counts, total = validate_sources()
    print(f"✓ CSV validation passed: {sum(counts.values()):,} rows, {total:,} bytes.", flush=True)
    bq_base = ["bq", f"--project_id={project}", "--format=prettyjson", "--quiet=true"]
    current = parse_json(run(bq_base + ["ls", "--datasets=true", "--max_results=10000"]))
    existing = {entry["datasetReference"]["datasetId"] for entry in current}
    locations = {}
    for layer in LAYERS:
        if layer in existing:
            info = parse_json(run(bq_base + ["show", f"{project}:{layer}"]))
            locations[layer] = info["location"]
    known_locations = {x.lower() for x in locations.values()}
    if len(known_locations) > 1:
        raise RuntimeError(f"Existing warehouse datasets are in different locations: {locations}")
    location = location_override or next(iter(locations.values()), "US")
    if not re.fullmatch(r"[a-zA-Z0-9-]+", location):
        raise ValueError("Invalid BigQuery location.")
    if known_locations and location.lower() not in known_locations:
        raise RuntimeError(f"Requested location {location} conflicts with existing datasets {locations}")
    def bq(*args):
        return run(bq_base + [f"--location={location}", *args])
    collisions = []
    for layer, names in LAYERS.items():
        if layer in existing:
            objects = parse_json(bq("ls", "--max_results=10000", f"{project}:{layer}"))
            collisions.extend(f"{layer}.{entry['tableReference']['tableId']}"
                              for entry in objects if entry["tableReference"]["tableId"] in names)
    if collisions and not replace:
        raise RuntimeError("Existing target objects: " + ", ".join(collisions) +
                           ". No writes performed. Use --replace only if you intend to refresh them.")
    # Expiration is in seconds; 60 days is the Sandbox maximum.
    for layer in LAYERS:
        if layer not in existing:
            bq("mk", "--dataset=true", "--default_table_expiration=5184000", f"{project}:{layer}")
            print(f"✓ Dataset created: {layer} ({location})", flush=True)
        else:
            print(f"✓ Reusing dataset: {layer} ({location})", flush=True)
    # CSV load jobs retain raw strings; clean conversions are deferred to Silver.
    for table, (path, columns) in SOURCES.items():
        schema = ",".join(name + ":STRING" for name in columns.split(","))
        bq("load", "--source_format=CSV", "--skip_leading_rows=1",
           "--allow_quoted_newlines=true", "--max_bad_records=0", f"--replace={str(replace).lower()}",
           f"{project}:bronze.{table}", str(ROOT / path), schema)
        info = parse_json(bq("show", f"{project}:bronze.{table}"))
        actual = int(info["numRows"])
        if actual != counts[table]:
            raise RuntimeError(f"Bronze {table}: expected {counts[table]}, loaded {actual}")
        print(f"✓ Bronze {table}: {actual:,} rows", flush=True)

    def query(sql, max_rows=100):
        return bq("query", "--use_legacy_sql=false", f"--maximum_bytes_billed={MAX_BYTES_BILLED}",
                  f"--max_rows={max_rows}", sql)

    for file in ("silver.sql", "gold.sql"):
        for sql in statements(file, project):
            # On initial runs, prevent overwriting a concurrently created object.
            if not replace:
                sql = sql.replace("CREATE OR REPLACE ", "CREATE ", 1)
            query(sql)
            name = re.search(r"CREATE (?:OR REPLACE )?(?:TABLE|VIEW) `([^\x60]+)`", sql)
            print(f"✓ Created {name.group(1) if name else file}", flush=True)
    for table in SOURCES:
        info = parse_json(bq("show", f"{project}:silver.{table}"))
        actual = int(info["numRows"])
        if table != "crm_cust_info" and actual != counts[table]:
            raise RuntimeError(f"Silver {table}: expected {counts[table]}, received {actual}")
        if table == "crm_cust_info" and not 0 < actual <= counts[table]:
            raise RuntimeError(f"Silver customer deduplication returned {actual} unexpected rows")
        print(f"✓ Silver {table}: {actual:,} rows", flush=True)
    checks = parse_json(query(select_sql("quality_checks.sql", project)))
    if not isinstance(checks, list) or len(checks) != 15:
        raise RuntimeError("Expected 15 data quality check results; received an unexpected response.")
    critical_failed = False
    print("\nQuality checks (zero = pass):")
    for row in checks:
        count = int(row["failure_count"])
        severity = row["severity"]
        state = "PASS" if count == 0 else ("FAIL" if severity == "critical" else "WARN")
        print(f"  {state:4} {row['test']}: {count:,}")
        if severity == "critical" and count:
            critical_failed = True
    print("\nMonthly sales preview:")
    results = parse_json(query(select_sql("monthly_sales.sql", project), max_rows=60))
    print(json.dumps(results, indent=2))
    if critical_failed:
        raise RuntimeError("At least one structural quality check failed; investigate before using Gold.")
    if not results:
        raise RuntimeError("Monthly sales report returned no rows.")
    print("\nSUCCESS: Bronze → Silver → Gold completed. Structural checks passed.")
    print("Review any WARN results as source-data exceptions. Billing was not enabled.")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", required=True, help="Existing Google Cloud project ID")
    parser.add_argument("--location", help="Optional location, defaults to existing warehouse region or US")
    parser.add_argument("--replace", action="store_true", help="Intentionally replace existing target warehouse objects")
    args = parser.parse_args()
    try:
        deploy(args.project, args.location, args.replace)
    except (RuntimeError, ValueError, OSError, KeyError, StopIteration) as exc:
        print(f"MIGRATION STOPPED: {exc}", file=sys.stderr)
        return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
