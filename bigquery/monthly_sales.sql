SELECT DATE_TRUNC(order_date, MONTH) AS sales_month,
  COUNT(DISTINCT order_number) AS orders,
  SUM(quantity) AS units_sold, SUM(sales_amount) AS sales_revenue
FROM `@PROJECT@.gold.fact_sales`
WHERE order_date IS NOT NULL
GROUP BY sales_month
ORDER BY sales_month;
