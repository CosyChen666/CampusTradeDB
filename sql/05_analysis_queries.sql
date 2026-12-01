-- CampusTradeDB analytical SQL (MySQL 8.0+)
USE CampusTradeDB;

/* ================================================================
   1. MOST ACTIVE BUYERS
   Successful activity is defined as PAID or COMPLETED orders.
   ================================================================ */
WITH buyer_order_summary AS (
    SELECT
        o.order_id,
        o.buyer_id,
        o.total_amount,
        SUM(oi.quantity) AS purchased_units,
        SUM(oi.line_total) AS order_spending
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status IN ('PAID','COMPLETED')
    GROUP BY o.order_id, o.buyer_id, o.total_amount
)
SELECT
    u.user_id,
    u.username,
    u.user_group,
    COUNT(bos.order_id) AS paid_order_count,
    SUM(bos.purchased_units) AS purchased_units,
    ROUND(SUM(bos.order_spending), 2) AS total_spending,
    ROUND(AVG(bos.total_amount), 2) AS average_order_value
FROM users u
JOIN buyer_order_summary bos ON bos.buyer_id = u.user_id
GROUP BY u.user_id, u.username, u.user_group
ORDER BY paid_order_count DESC, total_spending DESC
LIMIT 10;

/* ================================================================
   2. MOST ACTIVE SELLERS
   Seller is derived from the listing owner, not copied from an order row.
   ================================================================ */
SELECT
    seller_id,
    seller_name,
    user_group,
    total_listings,
    active_listings,
    paid_order_count,
    sold_units,
    ROUND(gross_sales, 2) AS gross_sales,
    credit_score,
    credit_level
FROM vw_seller_performance
ORDER BY paid_order_count DESC, gross_sales DESC
LIMIT 10;

/* ================================================================
   3. CATEGORY POPULARITY AND PRICE DISTRIBUTION
   Includes listing supply, sold units, successful orders and price statistics.
   ================================================================ */
WITH listing_category_stats AS (
    SELECT
        category_id,
        COUNT(*) AS listing_count,
        SUM(listing_status = 'ACTIVE') AS active_listing_count,
        ROUND(AVG(CASE WHEN listing_status <> 'REMOVED' THEN price END),2) AS average_list_price,
        MIN(CASE WHEN listing_status <> 'REMOVED' THEN price END) AS minimum_list_price,
        MAX(CASE WHEN listing_status <> 'REMOVED' THEN price END) AS maximum_list_price,
        SUM(CASE WHEN listing_status <> 'REMOVED' AND price < 25 THEN 1 ELSE 0 END) AS band_under_25,
        SUM(CASE WHEN listing_status <> 'REMOVED' AND price >= 25 AND price < 50 THEN 1 ELSE 0 END) AS band_25_49,
        SUM(CASE WHEN listing_status <> 'REMOVED' AND price >= 50 AND price < 100 THEN 1 ELSE 0 END) AS band_50_99,
        SUM(CASE WHEN listing_status <> 'REMOVED' AND price >= 100 AND price < 250 THEN 1 ELSE 0 END) AS band_100_249,
        SUM(CASE WHEN listing_status <> 'REMOVED' AND price >= 250 THEN 1 ELSE 0 END) AS band_250_plus
    FROM listings
    GROUP BY category_id
),
sales_category_stats AS (
    SELECT
        l.category_id,
        SUM(oi.quantity) AS sold_units,
        COUNT(DISTINCT o.order_id) AS paid_order_count
    FROM listings l
    JOIN order_items oi ON oi.listing_id = l.listing_id
    JOIN orders o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('PAID','COMPLETED')
    GROUP BY l.category_id
)
SELECT
    c.category_id,
    c.category_name,
    COALESCE(ls.listing_count,0) AS listing_count,
    COALESCE(ls.active_listing_count,0) AS active_listing_count,
    COALESCE(ss.sold_units,0) AS sold_units,
    COALESCE(ss.paid_order_count,0) AS paid_order_count,
    ls.average_list_price,
    ls.minimum_list_price,
    ls.maximum_list_price,
    COALESCE(ls.band_under_25,0) AS band_under_25,
    COALESCE(ls.band_25_49,0) AS band_25_49,
    COALESCE(ls.band_50_99,0) AS band_50_99,
    COALESCE(ls.band_100_249,0) AS band_100_249,
    COALESCE(ls.band_250_plus,0) AS band_250_plus
FROM categories c
LEFT JOIN listing_category_stats ls ON ls.category_id = c.category_id
LEFT JOIN sales_category_stats ss ON ss.category_id = c.category_id
ORDER BY sold_units DESC, listing_count DESC;

/* ================================================================
   4. TRADING BEHAVIOUR ACROSS USER GROUPS
   Buyer count, order frequency, spending and average ticket size.
   ================================================================ */
WITH buyer_order_summary AS (
    SELECT
        o.order_id,
        o.buyer_id,
        o.total_amount,
        SUM(oi.quantity) AS purchased_units,
        SUM(oi.line_total) AS order_spending
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status IN ('PAID','COMPLETED')
    GROUP BY o.order_id, o.buyer_id, o.total_amount
)
SELECT
    u.user_group,
    COUNT(DISTINCT bos.buyer_id) AS active_buyer_count,
    COUNT(bos.order_id) AS paid_order_count,
    COALESCE(SUM(bos.purchased_units),0) AS purchased_units,
    ROUND(COALESCE(SUM(bos.order_spending),0),2) AS total_spending,
    ROUND(AVG(bos.total_amount),2) AS average_order_value,
    ROUND(COUNT(bos.order_id) / NULLIF(COUNT(DISTINCT bos.buyer_id),0),2) AS orders_per_buyer
FROM users u
LEFT JOIN buyer_order_summary bos ON bos.buyer_id = u.user_id
GROUP BY u.user_group
ORDER BY total_spending DESC;

/* ================================================================
   5. HOW COMMENTS RELATE TO SELLER CREDIT
   The stored score is AVG(seller_rating) * 20. This is a project rule,
   not a general-purpose credit-scoring standard.
   ================================================================ */
SELECT
    u.user_id AS seller_id,
    u.username AS seller_name,
    COUNT(c.comment_id) AS seller_review_count,
    ROUND(AVG(c.seller_rating),2) AS average_seller_rating,
    u.credit_score,
    fn_get_credit_level(u.credit_score) AS credit_level
FROM users u
LEFT JOIN comments c
       ON c.seller_id = u.user_id
      AND c.seller_rating IS NOT NULL
GROUP BY u.user_id, u.username, u.credit_score
HAVING COUNT(c.comment_id) > 0
ORDER BY average_seller_rating DESC, seller_review_count DESC;

/* ================================================================
   6. ATTRACTIVE-PRICE LISTINGS WITH LOW EXPOSURE
   Price index < 0.80 means listing price is at least 20% below the
   average active listing price in the same category. Low exposure means
   impressions are below the average for that category. A sale is required
   as evidence of demand; this is a promotion candidate, not causal proof.
   ================================================================ */
WITH category_benchmarks AS (
    SELECT category_id, AVG(price) AS category_average_price
    FROM listings
    WHERE listing_status = 'ACTIVE'
    GROUP BY category_id
),
category_exposure AS (
    SELECT l.category_id, AVG(p.impressions) AS category_average_impressions
    FROM listings l
    JOIN vw_listing_performance p ON p.listing_id = l.listing_id
    WHERE l.listing_status = 'ACTIVE'
    GROUP BY l.category_id
)
SELECT
    p.listing_id,
    p.title,
    p.category_name,
    p.seller_id,
    p.price,
    ROUND(cb.category_average_price,2) AS category_average_price,
    ROUND(p.price / cb.category_average_price,2) AS price_index,
    p.impressions,
    ROUND(ce.category_average_impressions,1) AS category_average_impressions,
    p.views,
    p.clicks,
    p.paid_order_count,
    p.sold_units,
    p.gross_sales,
    p.view_to_click_rate
FROM vw_listing_performance p
JOIN category_benchmarks cb ON cb.category_id = p.category_id
JOIN category_exposure ce ON ce.category_id = p.category_id
WHERE p.listing_status = 'ACTIVE'
  AND p.price / cb.category_average_price < 0.80
  AND p.impressions < ce.category_average_impressions
  AND p.paid_order_count > 0
ORDER BY p.paid_order_count DESC, p.impressions ASC;

/* ================================================================
   7. PLATFORM REVENUE BY MONTH
   ================================================================ */
SELECT
    revenue_month,
    revenue_item_count,
    ROUND(gross_transaction_amount,2) AS gross_transaction_amount,
    ROUND(platform_revenue,2) AS platform_revenue
FROM vw_monthly_platform_revenue
ORDER BY revenue_month;

/* ================================================================
   8. PLATFORM REVENUE BY CATEGORY
   ================================================================ */
SELECT
    c.category_name,
    COUNT(rr.revenue_id) AS charged_order_item_count,
    ROUND(SUM(rr.gross_amount),2) AS gross_transaction_amount,
    ROUND(SUM(rr.commission_amount),2) AS platform_revenue,
    ROUND(AVG(rr.commission_amount),2) AS average_commission_per_item
FROM revenue_records rr
JOIN order_items oi ON oi.item_id = rr.order_item_id
JOIN listings l ON l.listing_id = oi.listing_id
JOIN categories c ON c.category_id = l.category_id
GROUP BY c.category_id, c.category_name
ORDER BY platform_revenue DESC;

/* ================================================================
   9. FUNNEL METRICS: IMPRESSION -> VIEW -> CLICK
   Purchases are shown alongside event counts for each listing.
   ================================================================ */
SELECT
    listing_id,
    title,
    category_name,
    impressions,
    views,
    clicks,
    impression_to_view_rate,
    view_to_click_rate,
    paid_order_count,
    sold_units
FROM vw_listing_performance
WHERE listing_status = 'ACTIVE'
ORDER BY impressions DESC;
