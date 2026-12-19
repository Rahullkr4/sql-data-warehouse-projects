CREATE OR REPLACE TABLE silver.crm_cust_info AS
SELECT CAST(cst_id AS INT64) cst_id,cst_key,TRIM(cst_firstname) cst_firstname,TRIM(cst_lastname) cst_lastname,
CASE UPPER(TRIM(cst_marital_status)) WHEN 'M' THEN 'Married' WHEN 'S' THEN 'Single' ELSE 'N/A' END cst_marital_status,
CASE UPPER(TRIM(cst_gndr)) WHEN 'M' THEN 'MALE' WHEN 'F' THEN 'FEMALE' ELSE 'N/A' END cst_gndr,
CAST(cst_create_date AS DATE) cst_create_date
FROM bronze.crm_cust_info b WHERE SAFE_CAST(cst_id AS INT64) IS NOT NULL
QUALIFY ROW_NUMBER() OVER(PARTITION BY cst_id ORDER BY cst_create_date DESC,TO_JSON_STRING(b))=1;
CREATE OR REPLACE TABLE silver.crm_prd_info AS
SELECT CAST(prd_id AS INT64) prd_id,REPLACE(LEFT(prd_key,5),'-','_') cat_id,SUBSTR(prd_key,7) prd_key,prd_nm,
COALESCE(CAST(prd_cost AS NUMERIC),0) prd_cost,
CASE UPPER(TRIM(prd_line)) WHEN 'M' THEN 'Mountain' WHEN 'R' THEN 'Road' WHEN 'S' THEN 'Other Sales' WHEN 'T' THEN 'Touring' ELSE 'N/A' END prd_line,
CAST(prd_start_dt AS DATE) prd_start_dt,
DATE_SUB(LEAD(CAST(prd_start_dt AS DATE)) OVER(PARTITION BY prd_key ORDER BY prd_start_dt), INTERVAL 1 DAY) prd_end_dt
FROM bronze.crm_prd_info;
CREATE OR REPLACE TABLE silver.crm_sales_details AS
WITH s AS (SELECT sls_ord_num,sls_prd_key,CAST(sls_cust_id AS INT64) sls_cust_id,
SAFE.PARSE_DATE('%Y%m%d',IF(LENGTH(sls_order_dt)=8,sls_order_dt,NULL)) sls_order_dt,
SAFE.PARSE_DATE('%Y%m%d',IF(LENGTH(sls_ship_dt)=8,sls_ship_dt,NULL)) sls_ship_dt,
SAFE.PARSE_DATE('%Y%m%d',IF(LENGTH(sls_due_dt)=8,sls_due_dt,NULL)) sls_due_dt,
CAST(sls_sales AS NUMERIC) a,CAST(sls_quantity AS INT64) q,CAST(sls_price AS NUMERIC) p FROM bronze.crm_sales_details)
SELECT * EXCEPT(a,q,p),IF(a IS NULL OR a<=0 OR a!=q*ABS(p),q*ABS(p),a) sls_sales,q sls_quantity,IF(p IS NULL OR p<=0,SAFE_DIVIDE(a,q),p) sls_price FROM s;
CREATE OR REPLACE TABLE silver.erp_cust_az12 AS
SELECT REGEXP_REPLACE(cid,'^NAS','') cid,IF(CAST(bdate AS DATE)>CURRENT_DATE(),NULL,CAST(bdate AS DATE)) bdate,
CASE WHEN UPPER(TRIM(gen)) IN ('M','MALE') THEN 'Male' WHEN UPPER(TRIM(gen)) IN ('F','FEMALE') THEN 'Female' ELSE 'N/A' END gen FROM bronze.erp_cust_az12;
CREATE OR REPLACE TABLE silver.erp_loc_a101 AS
SELECT REPLACE(cid,'-','') cid,CASE TRIM(cntry) WHEN 'DE' THEN 'Germany' WHEN 'US' THEN 'United States' WHEN 'USA' THEN 'United States' ELSE COALESCE(NULLIF(TRIM(cntry),''),'N/A') END cntry FROM bronze.erp_loc_a101;
CREATE OR REPLACE TABLE silver.erp_px_cat_g1v2 AS
SELECT id,cat,subcat,IF(TRIM(maintenance) IN ('Yes','No'),TRIM(maintenance),NULL) maintenance FROM bronze.erp_px_cat_g1v2;
CREATE OR REPLACE VIEW gold.dim_customers AS
SELECT ROW_NUMBER() OVER(ORDER BY cst_id) customer_key,cst_id customer_id,cst_key customer_number,cst_firstname first_name,cst_lastname last_name,l.cntry country,cst_marital_status marital_status,COALESCE(NULLIF(cst_gndr,'N/A'),UPPER(e.gen),'N/A') gender,e.bdate birthdate,cst_create_date create_date
FROM silver.crm_cust_info c LEFT JOIN silver.erp_cust_az12 e ON c.cst_key=e.cid LEFT JOIN silver.erp_loc_a101 l ON c.cst_key=l.cid;
CREATE OR REPLACE VIEW gold.dim_products AS
SELECT ROW_NUMBER() OVER(ORDER BY prd_start_dt,prd_key) product_key,prd_id product_id,prd_key product_number,prd_nm product_name,cat_id category_id,cat category,subcat subcategory,maintenance,prd_cost cost,prd_line product_line,prd_start_dt start_date
FROM silver.crm_prd_info p LEFT JOIN silver.erp_px_cat_g1v2 x ON p.cat_id=x.id WHERE prd_end_dt IS NULL;
CREATE OR REPLACE VIEW gold.fact_sales AS
SELECT sls_ord_num order_number,product_key,customer_key,sls_order_dt order_date,sls_ship_dt shipping_date,sls_due_dt due_date,sls_sales sales_amount,sls_quantity quantity,sls_price price
FROM silver.crm_sales_details LEFT JOIN gold.dim_products ON sls_prd_key=product_number LEFT JOIN gold.dim_customers ON sls_cust_id=customer_id;
