-- A zero failure_count is expected for structural (critical) checks.
-- Advisory checks flag source-quality issues rather than dropping records.
SELECT 'critical' AS severity, 'customer_id_unique_nonnull' AS test,
  (SELECT COUNT(*) FROM (SELECT cst_id FROM `@PROJECT@.silver.crm_cust_info`
   GROUP BY cst_id HAVING cst_id IS NULL OR COUNT(*) > 1)) AS failure_count
UNION ALL SELECT 'critical', 'crm_sales_row_preservation',
  ABS((SELECT COUNT(*) FROM `@PROJECT@.bronze.crm_sales_details`) -
      (SELECT COUNT(*) FROM `@PROJECT@.silver.crm_sales_details`))
UNION ALL SELECT 'critical', 'fact_sales_row_preservation',
  ABS((SELECT COUNT(*) FROM `@PROJECT@.silver.crm_sales_details`) -
      (SELECT COUNT(*) FROM `@PROJECT@.gold.fact_sales`))
UNION ALL SELECT 'critical', 'customer_dimension_keys',
  (SELECT COUNT(*) FROM (SELECT customer_key FROM `@PROJECT@.gold.dim_customers`
   GROUP BY customer_key HAVING customer_key IS NULL OR COUNT(*) > 1))
UNION ALL SELECT 'critical', 'product_dimension_keys',
  (SELECT COUNT(*) FROM (SELECT product_key FROM `@PROJECT@.gold.dim_products`
   GROUP BY product_key HAVING product_key IS NULL OR COUNT(*) > 1))
UNION ALL SELECT 'critical', 'customer_dimension_natural_keys',
  (SELECT COUNT(*) FROM (SELECT customer_id FROM `@PROJECT@.gold.dim_customers`
   GROUP BY customer_id HAVING customer_id IS NULL OR COUNT(*) > 1))
UNION ALL SELECT 'critical', 'product_dimension_natural_keys',
  (SELECT COUNT(*) FROM (SELECT product_number FROM `@PROJECT@.gold.dim_products`
   GROUP BY product_number HAVING product_number IS NULL OR COUNT(*) > 1))
UNION ALL SELECT 'advisory', 'missing_fact_customer',
  (SELECT COUNTIF(customer_key IS NULL) FROM `@PROJECT@.gold.fact_sales`)
UNION ALL SELECT 'advisory', 'missing_fact_product',
  (SELECT COUNTIF(product_key IS NULL) FROM `@PROJECT@.gold.fact_sales`)
UNION ALL SELECT 'advisory', 'invalid_sales_dates',
  (SELECT COUNTIF(sls_order_dt IS NULL OR sls_ship_dt IS NULL OR sls_due_dt IS NULL
    OR sls_order_dt > sls_ship_dt OR sls_order_dt > sls_due_dt) FROM `@PROJECT@.silver.crm_sales_details`)
UNION ALL SELECT 'advisory', 'invalid_sales_amount_quantity_or_price',
  (SELECT COUNTIF(sls_sales IS NULL OR sls_quantity IS NULL OR sls_price IS NULL
    OR sls_sales <= 0 OR sls_quantity <= 0 OR sls_price <= 0
    OR ABS(sls_sales - sls_quantity * sls_price) > NUMERIC '0.000001')
   FROM `@PROJECT@.silver.crm_sales_details`)
UNION ALL SELECT 'advisory', 'invalid_product_period',
  (SELECT COUNTIF(prd_start_dt IS NULL OR prd_end_dt < prd_start_dt) FROM `@PROJECT@.silver.crm_prd_info`)
UNION ALL SELECT 'advisory', 'invalid_product_id_or_cost',
  (SELECT COUNTIF(prd_id IS NULL OR prd_cost < 0 OR prd_cost IS NULL) FROM `@PROJECT@.silver.crm_prd_info`)
UNION ALL SELECT 'advisory', 'duplicate_product_id',
  (SELECT COUNT(*) FROM (SELECT prd_id FROM `@PROJECT@.silver.crm_prd_info` GROUP BY prd_id HAVING COUNT(*) > 1))
UNION ALL SELECT 'advisory', 'out_of_range_birthdate',
  (SELECT COUNTIF(bdate < DATE '1924-01-01' OR bdate > CURRENT_DATE()) FROM `@PROJECT@.silver.erp_cust_az12`)
ORDER BY severity DESC, test;
