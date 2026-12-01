-- OPTIONAL, STATE-CHANGING DEMONSTRATION.
-- Run only after 01_schema.sql through 06_validation.sql have completed.
-- It creates a new two-item order, pays it, completes it, and submits a review.
USE CampusTradeDB;

SET @demo_order_id = NULL;

-- User 1 buys listing 2 (seller 2), then adds listing 3 (seller 3).
CALL sp_place_order(1, 2, 1, @demo_order_id);
CALL sp_add_order_item(@demo_order_id, 3, 1);

-- Payment creates one revenue row per order item through a trigger.
CALL sp_pay_order(@demo_order_id);
CALL sp_complete_order(@demo_order_id);

-- The review is validated against the completed order and refreshes seller credit automatically.
CALL sp_add_review(
    1,
    @demo_order_id,
    2,
    5,
    5,
    'Demo review: item matched the listing and the seller communicated clearly.'
);

SELECT @demo_order_id AS demo_order_id;

SELECT
    o.order_id,
    o.order_status,
    o.total_amount,
    oi.listing_id,
    l.title,
    oi.quantity,
    oi.unit_price,
    oi.line_total,
    rr.commission_rate,
    rr.commission_amount
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN listings l ON l.listing_id = oi.listing_id
LEFT JOIN revenue_records rr ON rr.order_item_id = oi.item_id
WHERE o.order_id = @demo_order_id;

SELECT
    l.listing_id,
    l.available_quantity,
    u.user_id AS seller_id,
    u.credit_score,
    fn_get_credit_level(u.credit_score) AS credit_level
FROM listings l
JOIN users u ON u.user_id = l.seller_id
WHERE l.listing_id = 2;

-- Optional cancellation test (uncomment to execute separately):
-- SET @cancel_order_id = NULL;
-- CALL sp_place_order(1, 4, 1, @cancel_order_id);
-- CALL sp_cancel_order(@cancel_order_id);
-- SELECT order_id, order_status FROM orders WHERE order_id = @cancel_order_id;
