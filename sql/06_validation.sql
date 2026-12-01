-- Read-only integrity validation for the seeded CampusTradeDB.
USE CampusTradeDB;

SELECT 'users' AS table_name, COUNT(*) AS row_count FROM users
UNION ALL SELECT 'categories', COUNT(*) FROM categories
UNION ALL SELECT 'listings', COUNT(*) FROM listings
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'comments', COUNT(*) FROM comments
UNION ALL SELECT 'revenue_records', COUNT(*) FROM revenue_records
UNION ALL SELECT 'listing_events', COUNT(*) FROM listing_events;

SELECT order_status, COUNT(*) AS order_count
FROM orders
GROUP BY order_status
ORDER BY order_status;

SELECT
    COUNT(*) AS paid_or_completed_order_items,
    (SELECT COUNT(*) FROM revenue_records) AS revenue_record_count,
    ROUND(SUM(rr.commission_amount),2) AS total_platform_revenue
FROM revenue_records rr;

DELIMITER $$
DROP PROCEDURE IF EXISTS sp_validate_campustradedb$$
CREATE PROCEDURE sp_validate_campustradedb()
BEGIN
    DECLARE v_order_total_issues INT DEFAULT 0;
    DECLARE v_order_without_items INT DEFAULT 0;
    DECLARE v_missing_revenue INT DEFAULT 0;
    DECLARE v_unexpected_revenue INT DEFAULT 0;
    DECLARE v_revenue_amount_issues INT DEFAULT 0;
    DECLARE v_inventory_issues INT DEFAULT 0;
    DECLARE v_credit_issues INT DEFAULT 0;
    DECLARE v_product_rating_issues INT DEFAULT 0;
    DECLARE v_fk_issues INT DEFAULT 0;
    DECLARE v_total_issues INT DEFAULT 0;

    SELECT COUNT(*) INTO v_order_total_issues
    FROM (
        SELECT o.order_id
        FROM orders o
        LEFT JOIN order_items oi ON oi.order_id = o.order_id
        GROUP BY o.order_id, o.total_amount
        HAVING ABS(o.total_amount - COALESCE(SUM(oi.line_total),0)) > 0.01
    ) x;

    SELECT COUNT(*) INTO v_order_without_items
    FROM orders o
    LEFT JOIN order_items oi ON oi.order_id = o.order_id
    WHERE oi.item_id IS NULL;

    SELECT COUNT(*) INTO v_missing_revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    LEFT JOIN revenue_records rr ON rr.order_item_id = oi.item_id
    WHERE o.order_status IN ('PAID','COMPLETED')
      AND rr.revenue_id IS NULL;

    SELECT COUNT(*) INTO v_unexpected_revenue
    FROM revenue_records rr
    JOIN order_items oi ON oi.item_id = rr.order_item_id
    JOIN orders o ON o.order_id = oi.order_id
    WHERE o.order_status NOT IN ('PAID','COMPLETED');

    SELECT COUNT(*) INTO v_revenue_amount_issues
    FROM revenue_records rr
    WHERE ABS(rr.commission_amount - fn_calculate_commission(rr.gross_amount, rr.commission_rate)) > 0.01
       OR ABS(rr.commission_rate - 0.0500) > 0.0001;

    SELECT COUNT(*) INTO v_inventory_issues
    FROM listings l
    WHERE l.available_quantity <> l.initial_quantity - COALESCE((
        SELECT SUM(oi.quantity)
        FROM order_items oi
        JOIN orders o ON o.order_id = oi.order_id
        WHERE oi.listing_id = l.listing_id
          AND o.order_status IN ('PENDING','PAID','COMPLETED')
    ),0);

    SELECT COUNT(*) INTO v_credit_issues
    FROM users u
    WHERE ABS(u.credit_score - COALESCE((
        SELECT ROUND(AVG(c.seller_rating) * 20,2)
        FROM comments c
        WHERE c.seller_id = u.user_id
          AND c.seller_rating IS NOT NULL
    ),80.00)) > 0.01;

    SELECT COUNT(*) INTO v_product_rating_issues
    FROM listings l
    WHERE NOT (l.avg_product_rating <=> (
        SELECT ROUND(AVG(c.product_rating),2)
        FROM comments c
        WHERE c.listing_id = l.listing_id
          AND c.product_rating IS NOT NULL
    ));

    SELECT
        (SELECT COUNT(*) FROM listings l LEFT JOIN users u ON u.user_id=l.seller_id WHERE u.user_id IS NULL) +
        (SELECT COUNT(*) FROM listings l LEFT JOIN categories c ON c.category_id=l.category_id WHERE c.category_id IS NULL) +
        (SELECT COUNT(*) FROM orders o LEFT JOIN users u ON u.user_id=o.buyer_id WHERE u.user_id IS NULL) +
        (SELECT COUNT(*) FROM order_items oi LEFT JOIN orders o ON o.order_id=oi.order_id WHERE o.order_id IS NULL) +
        (SELECT COUNT(*) FROM order_items oi LEFT JOIN listings l ON l.listing_id=oi.listing_id WHERE l.listing_id IS NULL) +
        (SELECT COUNT(*) FROM comments c LEFT JOIN users u ON u.user_id=c.reviewer_id WHERE u.user_id IS NULL) +
        (SELECT COUNT(*) FROM comments c LEFT JOIN listings l ON l.listing_id=c.listing_id WHERE l.listing_id IS NULL) +
        (SELECT COUNT(*) FROM comments c LEFT JOIN users u ON u.user_id=c.seller_id WHERE u.user_id IS NULL)
    INTO v_fk_issues;

    SET v_total_issues = v_order_total_issues + v_order_without_items + v_missing_revenue +
                         v_unexpected_revenue + v_revenue_amount_issues + v_inventory_issues +
                         v_credit_issues + v_product_rating_issues + v_fk_issues;

    SELECT
        v_order_total_issues AS order_total_issues,
        v_order_without_items AS orders_without_items,
        v_missing_revenue AS missing_revenue_records,
        v_unexpected_revenue AS revenue_for_unpaid_orders,
        v_revenue_amount_issues AS revenue_calculation_issues,
        v_inventory_issues AS inventory_issues,
        v_credit_issues AS credit_score_issues,
        v_product_rating_issues AS product_rating_issues,
        v_fk_issues AS orphan_reference_issues,
        v_total_issues AS total_issues;

    IF v_total_issues > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CampusTradeDB validation failed; inspect the issue counts returned above';
    ELSE
        SELECT 'PASS: all CampusTradeDB integrity checks returned zero issues.' AS validation_result;
    END IF;
END$$
DELIMITER ;

CALL sp_validate_campustradedb();
DROP PROCEDURE IF EXISTS sp_validate_campustradedb;
