-- Read-only pipeline inspection. Run in the US location of the warehouse project.
SELECT '1 Bronze' AS stage, 'CRM + ERP' AS output,
  (SELECT COUNT(*) FROM bronze.crm_cust_info) +
  (SELECT COUNT(*) FROM bronze.crm_prd_info) +
  (SELECT COUNT(*) FROM bronze.crm_sales_details) +
  (SELECT COUNT(*) FROM bronze.erp_cust_az12) +
  (SELECT COUNT(*) FROM bronze.erp_loc_a101) +
  (SELECT COUNT(*) FROM bronze.erp_px_cat_g1v2) AS row_count,
  'Six source files' AS detail
UNION ALL SELECT '2 Silver', 'CRM + ERP',
  (SELECT COUNT(*) FROM silver.crm_cust_info) +
  (SELECT COUNT(*) FROM silver.crm_prd_info) +
  (SELECT COUNT(*) FROM silver.crm_sales_details) +
  (SELECT COUNT(*) FROM silver.erp_cust_az12) +
  (SELECT COUNT(*) FROM silver.erp_loc_a101) +
  (SELECT COUNT(*) FROM silver.erp_px_cat_g1v2),
  'Cleaned records including product history'
UNION ALL SELECT '3 Gold', 'dim_customers', COUNT(*), 'Customer profiles' FROM gold.dim_customers
UNION ALL SELECT '3 Gold', 'dim_products', COUNT(*), 'Current products' FROM gold.dim_products
UNION ALL SELECT '3 Gold', 'fact_sales', COUNT(*),
  FORMAT("%'d orders | %'d units | %'d revenue", COUNT(DISTINCT order_number), SUM(quantity), CAST(SUM(sales_amount) AS INT64))
FROM gold.fact_sales
ORDER BY stage, output;
