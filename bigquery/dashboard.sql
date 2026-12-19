-- Aggregate output for the dashboard. Each breakdown is independent.
WITH sales AS (
  SELECT f.*, p.product_name, p.category, c.country, c.gender, c.marital_status
  FROM gold.fact_sales f
  JOIN gold.dim_products p USING (product_key)
  JOIN gold.dim_customers c USING (customer_key)
)
SELECT metric, label, SUM(sales_amount) AS revenue,
  COUNT(DISTINCT order_number) AS orders,
  COUNT(DISTINCT customer_key) AS customers, SUM(quantity) AS units
FROM sales CROSS JOIN UNNEST([
  STRUCT('All' AS metric, 'Total' AS label),
  ('Year', FORMAT_DATE('%Y',order_date)), ('Month', FORMAT_DATE('%Y-%m',order_date)),
  ('Country',country), ('Product',product_name), ('Category',category),
  ('Gender',gender), ('Marital',marital_status)
])
GROUP BY metric,label
QUALIFY metric != 'Product' OR ROW_NUMBER() OVER (
  PARTITION BY metric ORDER BY SUM(sales_amount) DESC, label
) <= 10
ORDER BY metric, revenue DESC;
