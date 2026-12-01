USE CampusTradeDB;

CREATE OR REPLACE VIEW vw_listing_performance AS
SELECT
    l.listing_id,
    l.title,
    l.seller_id,
    u.username AS seller_name,
    l.category_id,
    c.category_name,
    l.price,
    l.available_quantity,
    l.listing_status,
    COALESCE(e.impressions, 0) AS impressions,
    COALESCE(e.views, 0) AS views,
    COALESCE(e.clicks, 0) AS clicks,
    COALESCE(s.paid_order_count, 0) AS paid_order_count,
    COALESCE(s.sold_units, 0) AS sold_units,
    COALESCE(s.gross_sales, 0.00) AS gross_sales,
    CASE WHEN COALESCE(e.impressions, 0) = 0 THEN 0
         ELSE ROUND(COALESCE(e.views, 0) / e.impressions, 4) END AS impression_to_view_rate,
    CASE WHEN COALESCE(e.views, 0) = 0 THEN 0
         ELSE ROUND(COALESCE(e.clicks, 0) / e.views, 4) END AS view_to_click_rate
FROM listings l
JOIN users u ON u.user_id = l.seller_id
JOIN categories c ON c.category_id = l.category_id
LEFT JOIN (
    SELECT listing_id,
           SUM(event_type = 'IMPRESSION') AS impressions,
           SUM(event_type = 'VIEW') AS views,
           SUM(event_type = 'CLICK') AS clicks
      FROM listing_events
     GROUP BY listing_id
) e ON e.listing_id = l.listing_id
LEFT JOIN (
    SELECT oi.listing_id,
           COUNT(DISTINCT o.order_id) AS paid_order_count,
           SUM(oi.quantity) AS sold_units,
           SUM(oi.line_total) AS gross_sales
      FROM order_items oi
      JOIN orders o ON o.order_id = oi.order_id
     WHERE o.order_status IN ('PAID', 'COMPLETED')
     GROUP BY oi.listing_id
) s ON s.listing_id = l.listing_id;

CREATE OR REPLACE VIEW vw_seller_performance AS
SELECT
    u.user_id AS seller_id,
    u.username AS seller_name,
    u.user_group,
    u.credit_score,
    fn_get_credit_level(u.credit_score) AS credit_level,
    COUNT(DISTINCT l.listing_id) AS total_listings,
    COUNT(DISTINCT CASE WHEN l.listing_status = 'ACTIVE' THEN l.listing_id END) AS active_listings,
    COUNT(DISTINCT CASE WHEN o.order_status IN ('PAID','COMPLETED') THEN o.order_id END) AS paid_order_count,
    COALESCE(SUM(CASE WHEN o.order_status IN ('PAID','COMPLETED') THEN oi.quantity ELSE 0 END), 0) AS sold_units,
    COALESCE(SUM(CASE WHEN o.order_status IN ('PAID','COMPLETED') THEN oi.line_total ELSE 0 END), 0.00) AS gross_sales
FROM users u
LEFT JOIN listings l ON l.seller_id = u.user_id
LEFT JOIN order_items oi ON oi.listing_id = l.listing_id
LEFT JOIN orders o ON o.order_id = oi.order_id
GROUP BY u.user_id, u.username, u.user_group, u.credit_score;

CREATE OR REPLACE VIEW vw_monthly_platform_revenue AS
SELECT
    DATE_FORMAT(rr.recorded_at, '%Y-%m') AS revenue_month,
    COUNT(*) AS revenue_item_count,
    SUM(rr.gross_amount) AS gross_transaction_amount,
    SUM(rr.commission_amount) AS platform_revenue
FROM revenue_records rr
GROUP BY DATE_FORMAT(rr.recorded_at, '%Y-%m');
