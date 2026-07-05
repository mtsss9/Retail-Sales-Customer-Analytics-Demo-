-- =====================================================================
-- DASHBOARD QUERIES — maps 1:1 to each KPI card and chart in dashboard/index.html
-- Run each query, then paste its output into the corresponding JS array/value.
-- Schema: standard Kaggle Olist Brazilian E-Commerce dataset.
-- =====================================================================


-- =====================================================================
-- KPI ROW (Page 1: Executive overview)
-- =====================================================================

-- Total revenue + total orders + average order value
SELECT
    ROUND(SUM(p.payment_value)::numeric, 2) AS total_revenue,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(p.payment_value) / COUNT(DISTINCT o.order_id)::numeric, 2) AS avg_order_value
FROM olist_orders_dataset o
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered';

-- Repeat customer rate (customers with 2+ delivered orders / all customers)
WITH order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(o.order_id) AS num_orders
    FROM olist_orders_dataset o
    JOIN olist_customers_dataset c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT
    ROUND(100.0 * SUM(CASE WHEN num_orders > 1 THEN 1 ELSE 0 END) / COUNT(*), 1) AS repeat_customer_rate_pct
FROM order_counts;


-- =====================================================================
-- CHART: Monthly revenue (chartRevenue) — feeds `months` + `revenue`
-- =====================================================================
SELECT
    TO_CHAR(DATE_TRUNC('month', o.order_purchase_timestamp), 'Mon') AS month_label,
    DATE_TRUNC('month', o.order_purchase_timestamp) AS month_sort,
    ROUND(SUM(p.payment_value)::numeric, 2) AS revenue
FROM olist_orders_dataset o
JOIN olist_order_payments_dataset p ON o.order_id = p.order_id
WHERE o.order_status = 'delivered'
GROUP BY 1, 2
ORDER BY month_sort;


-- =====================================================================
-- CHART: Revenue by category (chartCategory) — feeds `categories` + `categoryRevenue`
-- Top 8 categories by revenue.
-- =====================================================================
SELECT
    p.product_category_name,
    ROUND(SUM(oi.price)::numeric, 2) AS revenue
FROM olist_order_items_dataset oi
JOIN olist_orders_dataset o    ON oi.order_id = o.order_id
JOIN olist_products_dataset p  ON oi.product_id = p.product_id
WHERE o.order_status = 'delivered'
GROUP BY p.product_category_name
ORDER BY revenue DESC
LIMIT 8;


-- =====================================================================
-- CHART: Revenue by state (chartState) — feeds `states` + `stateRevenue`
-- Top 8 states by revenue.
-- =====================================================================
SELECT
    c.customer_state,
    ROUND(SUM(oi.price)::numeric, 2) AS revenue
FROM olist_order_items_dataset oi
JOIN olist_orders_dataset o     ON oi.order_id = o.order_id
JOIN olist_customers_dataset c  ON o.customer_id = c.customer_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC
LIMIT 8;


-- =====================================================================
-- KPI ROW (Page 2: Operations & risk)
-- =====================================================================

-- Avg delivery time (days) + avg days over/under estimate
SELECT
    ROUND(AVG(EXTRACT(DAY FROM (o.order_delivered_customer_date - o.order_purchase_timestamp)))::numeric, 1) AS avg_delivery_days,
    ROUND(AVG(EXTRACT(DAY FROM (o.order_delivered_customer_date - o.order_estimated_delivery_date)))::numeric, 1) AS avg_days_vs_estimate
FROM olist_orders_dataset o
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL;

-- Late delivery rate
SELECT
    ROUND(100.0 * SUM(CASE WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN 1 ELSE 0 END)
        / COUNT(*), 1) AS late_delivery_rate_pct
FROM olist_orders_dataset o
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL;

-- Avg review score (overall)
SELECT ROUND(AVG(review_score)::numeric, 2) AS avg_review_score
FROM olist_order_reviews_dataset;

-- Flagged sellers count (same condition as the seller risk table below)
SELECT COUNT(*) AS flagged_seller_count
FROM (
    SELECT oi.seller_id
    FROM olist_order_items_dataset oi
    JOIN olist_order_reviews_dataset r ON oi.order_id = r.order_id
    GROUP BY oi.seller_id
    HAVING COUNT(DISTINCT oi.order_id) > 50
       AND AVG(r.review_score) < 3
) flagged;


-- =====================================================================
-- CHART: Delivery performance (chartDelivery) — feeds `deliveryBuckets` + `deliveryCounts`
-- =====================================================================
SELECT
    CASE
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date - INTERVAL '3 days' THEN 'Early'
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date THEN 'On time'
        ELSE 'Late'
    END AS delivery_bucket,
    COUNT(*) AS order_count
FROM olist_orders_dataset o
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery_bucket
ORDER BY
    CASE delivery_bucket WHEN 'Early' THEN 1 WHEN 'On time' THEN 2 ELSE 3 END;


-- =====================================================================
-- CHART: Review score vs delivery (chartReview) — feeds `reviewByBucket`
-- =====================================================================
SELECT
    CASE
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date - INTERVAL '3 days' THEN 'Early'
        WHEN o.order_delivered_customer_date <= o.order_estimated_delivery_date THEN 'On time'
        ELSE 'Late'
    END AS delivery_bucket,
    ROUND(AVG(r.review_score)::numeric, 2) AS avg_review_score
FROM olist_orders_dataset o
JOIN olist_order_reviews_dataset r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery_bucket
ORDER BY
    CASE delivery_bucket WHEN 'Early' THEN 1 WHEN 'On time' THEN 2 ELSE 3 END;


-- =====================================================================
-- TABLE: Seller risk table (sellerTable) — feeds `sellers`
-- High order volume, low review score sellers.
-- =====================================================================
SELECT
    oi.seller_id,
    COUNT(DISTINCT oi.order_id) AS orders,
    ROUND(AVG(r.review_score)::numeric, 1) AS avg_review,
    ROUND(SUM(oi.price)::numeric, 2) AS revenue
FROM olist_order_items_dataset oi
JOIN olist_order_reviews_dataset r ON oi.order_id = r.order_id
GROUP BY oi.seller_id
HAVING COUNT(DISTINCT oi.order_id) > 50
   AND AVG(r.review_score) < 3
ORDER BY revenue DESC
LIMIT 6;
