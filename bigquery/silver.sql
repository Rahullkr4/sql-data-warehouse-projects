-- @PROJECT@ is substituted by migrate.py. Full-refresh tables avoid Sandbox DML.
CREATE OR REPLACE TABLE `@PROJECT@.silver.crm_cust_info` AS
WITH typed AS (
  SELECT SAFE_CAST(TRIM(cst_id) AS INT64) AS cst_id,
    TRIM(cst_key) AS cst_key, TRIM(cst_firstname) AS cst_firstname,
    TRIM(cst_lastname) AS cst_lastname,
    CASE UPPER(TRIM(cst_marital_status)) WHEN 'S' THEN 'Single' WHEN 'M' THEN 'Married' ELSE 'N/A' END AS cst_marital_status,
    CASE UPPER(TRIM(cst_gndr)) WHEN 'F' THEN 'FEMALE' WHEN 'M' THEN 'MALE' ELSE 'N/A' END AS cst_gndr,
    SAFE_CAST(TRIM(cst_create_date) AS DATE) AS cst_create_date
  FROM `@PROJECT@.bronze.crm_cust_info`
)
SELECT *, CURRENT_DATETIME() AS dwh_create_date
FROM typed WHERE cst_id IS NOT NULL
QUALIFY ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC,
  cst_key, cst_firstname, cst_lastname, cst_marital_status, cst_gndr) = 1;

CREATE OR REPLACE TABLE `@PROJECT@.silver.crm_prd_info` AS
WITH typed AS (
  SELECT SAFE_CAST(TRIM(prd_id) AS INT64) AS prd_id,
    TRIM(prd_key) AS source_key, TRIM(prd_nm) AS prd_nm,
    COALESCE(SAFE_CAST(TRIM(prd_cost) AS INT64), 0) AS prd_cost,
    CASE UPPER(TRIM(prd_line))
      WHEN 'M' THEN 'Mountain' WHEN 'R' THEN 'Road'
      WHEN 'S' THEN 'Other Sales' WHEN 'T' THEN 'Touring' ELSE 'N/A'
    END AS prd_line,
    SAFE_CAST(TRIM(prd_start_dt) AS DATE) AS prd_start_dt
  FROM `@PROJECT@.bronze.crm_prd_info`
)
SELECT prd_id, REPLACE(SUBSTR(source_key, 1, 5), '-', '_') AS cat_id,
  SUBSTR(source_key, 7) AS prd_key, prd_nm, prd_cost, prd_line, prd_start_dt,
  DATE_SUB(LEAD(prd_start_dt) OVER (PARTITION BY source_key ORDER BY prd_start_dt, prd_id), INTERVAL 1 DAY) AS prd_end_dt,
  CURRENT_DATETIME() AS dwh_create_date
FROM typed;

CREATE OR REPLACE TABLE `@PROJECT@.silver.crm_sales_details` AS
WITH typed AS (
  SELECT TRIM(sls_ord_num) AS sls_ord_num, TRIM(sls_prd_key) AS sls_prd_key,
    SAFE_CAST(TRIM(sls_cust_id) AS INT64) AS sls_cust_id,
    IF(REGEXP_CONTAINS(TRIM(sls_order_dt), r'^\d{8}$'), SAFE.PARSE_DATE('%Y%m%d', TRIM(sls_order_dt)), NULL) AS sls_order_dt,
    IF(REGEXP_CONTAINS(TRIM(sls_ship_dt), r'^\d{8}$'), SAFE.PARSE_DATE('%Y%m%d', TRIM(sls_ship_dt)), NULL) AS sls_ship_dt,
    IF(REGEXP_CONTAINS(TRIM(sls_due_dt), r'^\d{8}$'), SAFE.PARSE_DATE('%Y%m%d', TRIM(sls_due_dt)), NULL) AS sls_due_dt,
    SAFE_CAST(TRIM(sls_sales) AS NUMERIC) AS raw_sales,
    SAFE_CAST(TRIM(sls_quantity) AS INT64) AS sls_quantity,
    SAFE_CAST(TRIM(sls_price) AS NUMERIC) AS raw_price
  FROM `@PROJECT@.bronze.crm_sales_details`
), corrected AS (
  SELECT *, CASE WHEN raw_price > 0 THEN raw_price
    WHEN raw_sales > 0 AND sls_quantity > 0 THEN SAFE_DIVIDE(raw_sales, CAST(sls_quantity AS NUMERIC))
    WHEN raw_price < 0 THEN ABS(raw_price)
    ELSE NULL END AS sls_price
  FROM typed
)
SELECT sls_ord_num, sls_prd_key, sls_cust_id, sls_order_dt, sls_ship_dt, sls_due_dt,
  CASE WHEN sls_quantity > 0 AND sls_price > 0 THEN CAST(sls_quantity AS NUMERIC) * sls_price
    ELSE raw_sales END AS sls_sales,
  sls_quantity, sls_price, CURRENT_DATETIME() AS dwh_create_date
FROM corrected;

CREATE OR REPLACE TABLE `@PROJECT@.silver.erp_cust_az12` AS
WITH typed AS (
  SELECT REGEXP_REPLACE(TRIM(cid), r'^NAS', '') AS cid,
    SAFE_CAST(TRIM(bdate) AS DATE) AS bdate, UPPER(TRIM(gen)) AS gen
  FROM `@PROJECT@.bronze.erp_cust_az12`
)
SELECT cid, IF(bdate > CURRENT_DATE(), NULL, bdate) AS bdate,
  CASE WHEN gen IN ('F', 'FEMALE') THEN 'Female' WHEN gen IN ('M', 'MALE') THEN 'Male' ELSE 'N/A' END AS gen,
  CURRENT_DATETIME() AS dwh_create_date
FROM typed;

CREATE OR REPLACE TABLE `@PROJECT@.silver.erp_loc_a101` AS
WITH cleaned AS (
  SELECT REPLACE(TRIM(cid), '-', '') AS cid, TRIM(cntry) AS cntry
  FROM `@PROJECT@.bronze.erp_loc_a101`
)
SELECT cid, CASE WHEN cntry IS NULL OR cntry = '' THEN 'N/A'
  WHEN UPPER(cntry) = 'DE' THEN 'Germany'
  WHEN UPPER(cntry) IN ('US', 'USA') THEN 'United States'
  ELSE cntry END AS cntry,
  CURRENT_DATETIME() AS dwh_create_date
FROM cleaned;

CREATE OR REPLACE TABLE `@PROJECT@.silver.erp_px_cat_g1v2` AS
SELECT TRIM(id) AS id, TRIM(cat) AS cat, TRIM(subcat) AS subcat,
  CASE UPPER(TRIM(maintenance)) WHEN 'YES' THEN 'Yes' WHEN 'NO' THEN 'No' ELSE NULL END AS maintenance,
  CURRENT_DATETIME() AS dwh_create_date
FROM `@PROJECT@.bronze.erp_px_cat_g1v2`;
