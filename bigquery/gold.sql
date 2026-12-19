-- Keep one row per natural key before joining to prevent fact fan-out.
CREATE OR REPLACE VIEW `@PROJECT@.gold.dim_customers` AS
WITH erp_customer AS (
  SELECT cid, bdate, gen FROM `@PROJECT@.silver.erp_cust_az12`
  QUALIFY ROW_NUMBER() OVER (PARTITION BY cid ORDER BY IF(gen = 'N/A', 1, 0), bdate DESC, gen) = 1
), erp_location AS (
  SELECT cid, cntry FROM `@PROJECT@.silver.erp_loc_a101`
  QUALIFY ROW_NUMBER() OVER (PARTITION BY cid ORDER BY IF(cntry = 'N/A', 1, 0), cntry) = 1
)
SELECT ROW_NUMBER() OVER (ORDER BY ci.cst_id) AS customer_key,
  ci.cst_id AS customer_id, ci.cst_key AS customer_number,
  ci.cst_firstname AS first_name, ci.cst_lastname AS last_name,
  la.cntry AS country, ci.cst_marital_status AS marital_status,
  CASE WHEN ci.cst_gndr != 'N/A' THEN ci.cst_gndr ELSE COALESCE(UPPER(ca.gen), 'N/A') END AS gender,
  ca.bdate AS birthdate, ci.cst_create_date AS create_date
FROM `@PROJECT@.silver.crm_cust_info` ci
LEFT JOIN erp_customer ca ON ci.cst_key = ca.cid
LEFT JOIN erp_location la ON ci.cst_key = la.cid;

CREATE OR REPLACE VIEW `@PROJECT@.gold.dim_products` AS
WITH active AS (
  SELECT * FROM `@PROJECT@.silver.crm_prd_info`
  WHERE prd_end_dt IS NULL
  QUALIFY ROW_NUMBER() OVER (PARTITION BY prd_key ORDER BY prd_start_dt DESC, prd_id DESC) = 1
), categories AS (
  SELECT id, cat, subcat, maintenance FROM `@PROJECT@.silver.erp_px_cat_g1v2`
  QUALIFY ROW_NUMBER() OVER (PARTITION BY id ORDER BY cat, subcat, maintenance) = 1
)
SELECT ROW_NUMBER() OVER (ORDER BY pn.prd_start_dt, pn.prd_key) AS product_key,
  pn.prd_id AS product_id, pn.prd_key AS product_number, pn.prd_nm AS product_name,
  pn.cat_id AS category_id, pc.cat AS category, pc.subcat AS subcategory,
  pc.maintenance, pn.prd_cost AS cost, pn.prd_line AS product_line, pn.prd_start_dt AS start_date
FROM active pn LEFT JOIN categories pc ON pn.cat_id = pc.id;

CREATE OR REPLACE VIEW `@PROJECT@.gold.fact_sales` AS
SELECT sd.sls_ord_num AS order_number, pr.product_key, cu.customer_key,
  sd.sls_order_dt AS order_date, sd.sls_ship_dt AS shipping_date, sd.sls_due_dt AS due_date,
  sd.sls_sales AS sales_amount, sd.sls_quantity AS quantity, sd.sls_price AS price
FROM `@PROJECT@.silver.crm_sales_details` sd
LEFT JOIN `@PROJECT@.gold.dim_products` pr ON sd.sls_prd_key = pr.product_number
LEFT JOIN `@PROJECT@.gold.dim_customers` cu ON sd.sls_cust_id = cu.customer_id;
