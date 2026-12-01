-- CampusTradeDB programmable objects for MySQL 8.0.30+
USE CampusTradeDB;

DELIMITER $$

-- Function 1: calculate the platform commission for one order item.
DROP FUNCTION IF EXISTS fn_calculate_commission$$
CREATE FUNCTION fn_calculate_commission(
    p_gross_amount DECIMAL(12,2),
    p_commission_rate DECIMAL(5,4)
)
RETURNS DECIMAL(12,2)
DETERMINISTIC
NO SQL
BEGIN
    RETURN ROUND(COALESCE(p_gross_amount, 0) * COALESCE(p_commission_rate, 0), 2);
END$$

-- Function 2: map a numeric seller credit score to a readable level.
DROP FUNCTION IF EXISTS fn_get_credit_level$$
CREATE FUNCTION fn_get_credit_level(p_credit_score DECIMAL(5,2))
RETURNS VARCHAR(24)
DETERMINISTIC
NO SQL
BEGIN
    RETURN CASE
        WHEN COALESCE(p_credit_score, 80) >= 90 THEN 'EXCELLENT'
        WHEN COALESCE(p_credit_score, 80) >= 80 THEN 'GOOD'
        WHEN COALESCE(p_credit_score, 80) >= 60 THEN 'FAIR'
        ELSE 'NEEDS_IMPROVEMENT'
    END;
END$$

-- Helper procedure: recalculate a seller's credit score from seller ratings.
DROP PROCEDURE IF EXISTS sp_refresh_seller_credit$$
CREATE PROCEDURE sp_refresh_seller_credit(IN p_seller_id BIGINT UNSIGNED)
BEGIN
    DECLARE v_score DECIMAL(5,2) DEFAULT 80.00;
    SELECT COALESCE(ROUND(AVG(seller_rating) * 20, 2), 80.00)
      INTO v_score
      FROM comments
     WHERE seller_id = p_seller_id
       AND seller_rating IS NOT NULL;

    UPDATE users
       SET credit_score = v_score
     WHERE user_id = p_seller_id;
END$$

-- Helper procedure: recalculate a listing's average product rating.
DROP PROCEDURE IF EXISTS sp_refresh_listing_rating$$
CREATE PROCEDURE sp_refresh_listing_rating(IN p_listing_id BIGINT UNSIGNED)
BEGIN
    DECLARE v_rating DECIMAL(3,2) DEFAULT NULL;
    SELECT ROUND(AVG(product_rating), 2)
      INTO v_rating
      FROM comments
     WHERE listing_id = p_listing_id
       AND product_rating IS NOT NULL;

    UPDATE listings
       SET avg_product_rating = v_rating
     WHERE listing_id = p_listing_id;
END$$

-- Utility procedure: rebuild all denormalized rating summaries after imports or corrections.
DROP PROCEDURE IF EXISTS sp_refresh_all_scores$$
CREATE PROCEDURE sp_refresh_all_scores()
BEGIN
    UPDATE users u
    LEFT JOIN (
        SELECT seller_id, ROUND(AVG(seller_rating) * 20, 2) AS calculated_score
          FROM comments
         WHERE seller_rating IS NOT NULL
         GROUP BY seller_id
    ) c ON c.seller_id = u.user_id
       SET u.credit_score = COALESCE(c.calculated_score, 80.00);

    UPDATE listings l
    LEFT JOIN (
        SELECT listing_id, ROUND(AVG(product_rating), 2) AS calculated_rating
          FROM comments
         WHERE product_rating IS NOT NULL
         GROUP BY listing_id
    ) c ON c.listing_id = l.listing_id
       SET l.avg_product_rating = c.calculated_rating;
END$$

-- Procedure: place an order with one initial item. Additional items may be added while PENDING.
DROP PROCEDURE IF EXISTS sp_place_order$$
CREATE PROCEDURE sp_place_order(
    IN p_buyer_id BIGINT UNSIGNED,
    IN p_listing_id BIGINT UNSIGNED,
    IN p_quantity INT UNSIGNED,
    OUT p_order_id BIGINT UNSIGNED
)
BEGIN
    DECLARE v_seller_id BIGINT UNSIGNED;
    DECLARE v_price DECIMAL(10,2);
    DECLARE v_listing_status VARCHAR(20);
    DECLARE v_account_status VARCHAR(20);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_quantity IS NULL OR p_quantity < 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be at least 1';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM users WHERE user_id = p_buyer_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Buyer does not exist';
    END IF;
    SELECT account_status INTO v_account_status
      FROM users WHERE user_id = p_buyer_id;
    IF v_account_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Buyer account is not active';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM listings WHERE listing_id = p_listing_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing does not exist';
    END IF;

    START TRANSACTION;
    SELECT seller_id, price, listing_status
      INTO v_seller_id, v_price, v_listing_status
      FROM listings
     WHERE listing_id = p_listing_id
     FOR UPDATE;

    IF v_listing_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing is not available';
    END IF;
    IF v_seller_id = p_buyer_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A seller cannot buy their own listing';
    END IF;

    INSERT INTO orders (buyer_id, order_status, total_amount, created_at)
    VALUES (p_buyer_id, 'PENDING', 0.00, CURRENT_TIMESTAMP);
    SET p_order_id = LAST_INSERT_ID();

    INSERT INTO order_items (order_id, listing_id, quantity, unit_price, line_total)
    VALUES (p_order_id, p_listing_id, p_quantity, v_price, ROUND(p_quantity * v_price, 2));

    UPDATE orders
       SET total_amount = (
           SELECT COALESCE(SUM(line_total), 0.00)
             FROM order_items
            WHERE order_id = p_order_id
       )
     WHERE order_id = p_order_id;
    COMMIT;
END$$

-- Procedure: add another listing to an existing PENDING order (supports multi-item orders).
DROP PROCEDURE IF EXISTS sp_add_order_item$$
CREATE PROCEDURE sp_add_order_item(
    IN p_order_id BIGINT UNSIGNED,
    IN p_listing_id BIGINT UNSIGNED,
    IN p_quantity INT UNSIGNED
)
BEGIN
    DECLARE v_order_status VARCHAR(20);
    DECLARE v_buyer_id BIGINT UNSIGNED;
    DECLARE v_seller_id BIGINT UNSIGNED;
    DECLARE v_price DECIMAL(10,2);
    DECLARE v_listing_status VARCHAR(20);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_quantity IS NULL OR p_quantity < 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be at least 1';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM orders WHERE order_id = p_order_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order does not exist';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM listings WHERE listing_id = p_listing_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing does not exist';
    END IF;
    START TRANSACTION;

    SELECT order_status, buyer_id
      INTO v_order_status, v_buyer_id
      FROM orders
     WHERE order_id = p_order_id
     FOR UPDATE;
    IF v_order_status <> 'PENDING' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Items can only be added to PENDING orders';
    END IF;

    SELECT seller_id, price, listing_status
      INTO v_seller_id, v_price, v_listing_status
      FROM listings
     WHERE listing_id = p_listing_id
     FOR UPDATE;
    IF v_listing_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing is not available';
    END IF;
    IF v_seller_id = v_buyer_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A buyer cannot purchase their own listing';
    END IF;

    INSERT INTO order_items (order_id, listing_id, quantity, unit_price, line_total)
    VALUES (p_order_id, p_listing_id, p_quantity, v_price, ROUND(p_quantity * v_price, 2));

    UPDATE orders
       SET total_amount = (
           SELECT COALESCE(SUM(line_total), 0.00)
             FROM order_items
            WHERE order_id = p_order_id
       )
     WHERE order_id = p_order_id;
    COMMIT;
END$$

-- Procedure: pay a PENDING order. The revenue trigger creates one record per order item.
DROP PROCEDURE IF EXISTS sp_pay_order$$
CREATE PROCEDURE sp_pay_order(IN p_order_id BIGINT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    START TRANSACTION;
    UPDATE orders
       SET order_status = 'PAID',
           paid_at = CURRENT_TIMESTAMP
     WHERE order_id = p_order_id
       AND order_status = 'PENDING';
    IF ROW_COUNT() <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order does not exist or is not PENDING';
    END IF;
    COMMIT;
END$$

-- Procedure: mark a paid order as fulfilled/completed.
DROP PROCEDURE IF EXISTS sp_complete_order$$
CREATE PROCEDURE sp_complete_order(IN p_order_id BIGINT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    START TRANSACTION;
    UPDATE orders
       SET order_status = 'COMPLETED',
           completed_at = CURRENT_TIMESTAMP
     WHERE order_id = p_order_id
       AND order_status = 'PAID';
    IF ROW_COUNT() <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only PAID orders can be completed';
    END IF;
    COMMIT;
END$$

-- Procedure: cancel a PENDING order. The order trigger restores reserved stock.
DROP PROCEDURE IF EXISTS sp_cancel_order$$
CREATE PROCEDURE sp_cancel_order(IN p_order_id BIGINT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    START TRANSACTION;
    UPDATE orders
       SET order_status = 'CANCELLED'
     WHERE order_id = p_order_id
       AND order_status = 'PENDING';
    IF ROW_COUNT() <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only PENDING orders can be cancelled';
    END IF;
    COMMIT;
END$$

-- Procedure: submit a review tied to a PAID/COMPLETED order item.
DROP PROCEDURE IF EXISTS sp_add_review$$
CREATE PROCEDURE sp_add_review(
    IN p_reviewer_id BIGINT UNSIGNED,
    IN p_order_id BIGINT UNSIGNED,
    IN p_listing_id BIGINT UNSIGNED,
    IN p_product_rating TINYINT UNSIGNED,
    IN p_seller_rating TINYINT UNSIGNED,
    IN p_comment_text VARCHAR(1000)
)
BEGIN
    DECLARE v_seller_id BIGINT UNSIGNED;
    IF NOT EXISTS (SELECT 1 FROM listings WHERE listing_id = p_listing_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing does not exist';
    END IF;
    SELECT seller_id INTO v_seller_id FROM listings WHERE listing_id = p_listing_id;
    INSERT INTO comments (
        reviewer_id, listing_id, seller_id, order_id,
        product_rating, seller_rating, comment_text, created_at
    ) VALUES (
        p_reviewer_id, p_listing_id, v_seller_id, p_order_id,
        p_product_rating, p_seller_rating, p_comment_text, CURRENT_TIMESTAMP
    );
END$$

-- Procedure: remove a listing and its comments/events. Keep listing rows referenced by historical orders.
DROP PROCEDURE IF EXISTS sp_remove_listing$$
CREATE PROCEDURE sp_remove_listing(IN p_listing_id BIGINT UNSIGNED)
BEGIN
    DECLARE v_order_history_count BIGINT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    IF NOT EXISTS (SELECT 1 FROM listings WHERE listing_id = p_listing_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing does not exist';
    END IF;
    START TRANSACTION;
    SELECT COUNT(*) INTO v_order_history_count
      FROM order_items WHERE listing_id = p_listing_id;

    DELETE FROM comments WHERE listing_id = p_listing_id;
    DELETE FROM listing_events WHERE listing_id = p_listing_id;

    IF v_order_history_count > 0 THEN
        UPDATE listings
           SET listing_status = 'REMOVED'
         WHERE listing_id = p_listing_id;
    ELSE
        DELETE FROM listings WHERE listing_id = p_listing_id;
    END IF;
    COMMIT;
END$$

-- Trigger 1: validate and reserve inventory atomically before an order item is inserted.
DROP TRIGGER IF EXISTS trg_order_items_bi_stock$$
CREATE TRIGGER trg_order_items_bi_stock
BEFORE INSERT ON order_items
FOR EACH ROW
BEGIN
    DECLARE v_order_status VARCHAR(20);
    DECLARE v_buyer_id BIGINT UNSIGNED;
    DECLARE v_seller_id BIGINT UNSIGNED;
    DECLARE v_listing_status VARCHAR(20);
    DECLARE v_rows_affected INT DEFAULT 0;

    SELECT order_status, buyer_id
      INTO v_order_status, v_buyer_id
      FROM orders
     WHERE order_id = NEW.order_id;
    SELECT seller_id, listing_status
      INTO v_seller_id, v_listing_status
      FROM listings
     WHERE listing_id = NEW.listing_id;

    IF v_order_status <> 'PENDING' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order items can only be inserted into PENDING orders';
    END IF;
    IF v_listing_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing is not active';
    END IF;
    IF v_buyer_id = v_seller_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Buyer and seller must be different users';
    END IF;

    UPDATE listings
       SET available_quantity = available_quantity - NEW.quantity
     WHERE listing_id = NEW.listing_id
       AND listing_status = 'ACTIVE'
       AND available_quantity >= NEW.quantity;
    SET v_rows_affected = ROW_COUNT();

    IF v_rows_affected <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient available quantity';
    END IF;
END$$

-- Trigger 2: validate order state transitions and set timestamps consistently.
DROP TRIGGER IF EXISTS trg_orders_bu_validate$$
CREATE TRIGGER trg_orders_bu_validate
BEFORE UPDATE ON orders
FOR EACH ROW
BEGIN
    IF OLD.order_status IN ('CANCELLED','COMPLETED') AND NEW.order_status <> OLD.order_status THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CANCELLED and COMPLETED orders are terminal states';
    END IF;
    IF OLD.order_status = 'PAID' AND NEW.order_status NOT IN ('PAID','COMPLETED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PAID orders can only transition to COMPLETED';
    END IF;
    IF OLD.order_status = 'PENDING' AND NEW.order_status IN ('PAID','COMPLETED') THEN
        SET NEW.paid_at = COALESCE(NEW.paid_at, CURRENT_TIMESTAMP);
    END IF;
    IF OLD.order_status = 'PAID' AND NEW.order_status = 'COMPLETED' THEN
        SET NEW.completed_at = COALESCE(NEW.completed_at, CURRENT_TIMESTAMP);
    END IF;
END$$

-- Trigger 3: create a single revenue record per order item when an order is first paid.
-- The UNIQUE(order_item_id) constraint makes revenue generation idempotent.
DROP TRIGGER IF EXISTS trg_orders_au_revenue_and_stock$$
CREATE TRIGGER trg_orders_au_revenue_and_stock
AFTER UPDATE ON orders
FOR EACH ROW
BEGIN
    IF OLD.order_status = 'PENDING' AND NEW.order_status IN ('PAID','COMPLETED') THEN
        INSERT INTO revenue_records (
            order_item_id, commission_rate, gross_amount, commission_amount, recorded_at
        )
        SELECT oi.item_id,
               0.0500,
               oi.line_total,
               fn_calculate_commission(oi.line_total, 0.0500),
               COALESCE(NEW.paid_at, NEW.completed_at, CURRENT_TIMESTAMP)
          FROM order_items oi
          LEFT JOIN revenue_records rr ON rr.order_item_id = oi.item_id
         WHERE oi.order_id = NEW.order_id
           AND rr.revenue_id IS NULL;
    END IF;

    IF OLD.order_status = 'PENDING' AND NEW.order_status = 'CANCELLED' THEN
        UPDATE listings l
        JOIN order_items oi ON oi.listing_id = l.listing_id
           SET l.available_quantity = l.available_quantity + oi.quantity
         WHERE oi.order_id = NEW.order_id;
    END IF;
END$$

-- Trigger 4: validate comment target and transaction eligibility when order_id is supplied.
DROP TRIGGER IF EXISTS trg_comments_bi_validate$$
CREATE TRIGGER trg_comments_bi_validate
BEFORE INSERT ON comments
FOR EACH ROW
BEGIN
    DECLARE v_match_count INT DEFAULT 0;
    IF NEW.reviewer_id = NEW.seller_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A user cannot review themselves as seller';
    END IF;
    SELECT COUNT(*) INTO v_match_count
      FROM listings
     WHERE listing_id = NEW.listing_id
       AND seller_id = NEW.seller_id;
    IF v_match_count <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Comment seller_id must match the listing owner';
    END IF;
    IF NEW.order_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_match_count
          FROM orders o
          JOIN order_items oi ON oi.order_id = o.order_id
         WHERE o.order_id = NEW.order_id
           AND o.buyer_id = NEW.reviewer_id
           AND o.order_status IN ('PAID','COMPLETED')
           AND oi.listing_id = NEW.listing_id;
        IF v_match_count = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Review requires a matching PAID or COMPLETED order item';
        END IF;
    END IF;
END$$

-- Trigger 5: update seller credit and listing rating after a comment is inserted.
DROP TRIGGER IF EXISTS trg_comments_ai_refresh_ratings$$
CREATE TRIGGER trg_comments_ai_refresh_ratings
AFTER INSERT ON comments
FOR EACH ROW
BEGIN
    CALL sp_refresh_seller_credit(NEW.seller_id);
    CALL sp_refresh_listing_rating(NEW.listing_id);
END$$

-- Trigger 6: validate edited comments and refresh both old/new aggregates.
DROP TRIGGER IF EXISTS trg_comments_bu_validate$$
CREATE TRIGGER trg_comments_bu_validate
BEFORE UPDATE ON comments
FOR EACH ROW
BEGIN
    DECLARE v_match_count INT DEFAULT 0;
    IF NEW.reviewer_id = NEW.seller_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A user cannot review themselves as seller';
    END IF;
    SELECT COUNT(*) INTO v_match_count
      FROM listings
     WHERE listing_id = NEW.listing_id
       AND seller_id = NEW.seller_id;
    IF v_match_count <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Comment seller_id must match the listing owner';
    END IF;
    IF NEW.order_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_match_count
          FROM orders o
          JOIN order_items oi ON oi.order_id = o.order_id
         WHERE o.order_id = NEW.order_id
           AND o.buyer_id = NEW.reviewer_id
           AND o.order_status IN ('PAID','COMPLETED')
           AND oi.listing_id = NEW.listing_id;
        IF v_match_count = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Review requires a matching PAID or COMPLETED order item';
        END IF;
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_comments_au_refresh_ratings$$
CREATE TRIGGER trg_comments_au_refresh_ratings
AFTER UPDATE ON comments
FOR EACH ROW
BEGIN
    CALL sp_refresh_seller_credit(OLD.seller_id);
    CALL sp_refresh_listing_rating(OLD.listing_id);
    IF NEW.seller_id <> OLD.seller_id THEN
        CALL sp_refresh_seller_credit(NEW.seller_id);
    END IF;
    IF NEW.listing_id <> OLD.listing_id THEN
        CALL sp_refresh_listing_rating(NEW.listing_id);
    END IF;
END$$

-- Trigger 7: recalculate aggregates when a comment is deleted.
DROP TRIGGER IF EXISTS trg_comments_ad_refresh_ratings$$
CREATE TRIGGER trg_comments_ad_refresh_ratings
AFTER DELETE ON comments
FOR EACH ROW
BEGIN
    CALL sp_refresh_seller_credit(OLD.seller_id);
    CALL sp_refresh_listing_rating(OLD.listing_id);
END$$

DELIMITER ;
