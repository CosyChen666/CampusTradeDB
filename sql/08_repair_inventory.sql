-- Repair inventory values after the initial sample-data import.
-- Root cause: listings.available_quantity was loaded with the post-reservation
-- quantity, then trg_order_items_bi_stock reserved the imported order items
-- again as they were inserted. This script recalculates stock from the
-- authoritative initial_quantity and non-cancelled order item quantities.
-- Safe to run more than once (idempotent). It does not change orders/items.

USE CampusTradeDB;

-- 1) Preview the listings whose available quantity does not match the
--    expected quantity after reservations for PENDING / PAID / COMPLETED orders.
SELECT
    l.listing_id,
    l.initial_quantity,
    l.available_quantity AS current_available_quantity,
    COALESCE(r.reserved_quantity, 0) AS reserved_quantity,
    l.initial_quantity - COALESCE(r.reserved_quantity, 0) AS expected_available_quantity,
    l.available_quantity - (l.initial_quantity - COALESCE(r.reserved_quantity, 0)) AS quantity_difference
FROM listings AS l
LEFT JOIN (
    SELECT oi.listing_id, SUM(oi.quantity) AS reserved_quantity
    FROM order_items AS oi
    JOIN orders AS o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('PENDING', 'PAID', 'COMPLETED')
    GROUP BY oi.listing_id
) AS r ON r.listing_id = l.listing_id
WHERE l.available_quantity <> l.initial_quantity - COALESCE(r.reserved_quantity, 0)
ORDER BY l.listing_id;

-- 2) Correct available_quantity. CANCELLED orders are excluded because their
--    stock should have been released. This is a deterministic recalculation,
--    not an additional decrement, so it is safe to re-run.
START TRANSACTION;

UPDATE listings AS l
LEFT JOIN (
    SELECT oi.listing_id, SUM(oi.quantity) AS reserved_quantity
    FROM order_items AS oi
    JOIN orders AS o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('PENDING', 'PAID', 'COMPLETED')
    GROUP BY oi.listing_id
) AS r ON r.listing_id = l.listing_id
SET l.available_quantity = l.initial_quantity - COALESCE(r.reserved_quantity, 0);

COMMIT;

-- 3) Recheck: this value must be 0.
SELECT COUNT(*) AS inventory_issues_after_repair
FROM listings AS l
LEFT JOIN (
    SELECT oi.listing_id, SUM(oi.quantity) AS reserved_quantity
    FROM order_items AS oi
    JOIN orders AS o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('PENDING', 'PAID', 'COMPLETED')
    GROUP BY oi.listing_id
) AS r ON r.listing_id = l.listing_id
WHERE l.available_quantity <> l.initial_quantity - COALESCE(r.reserved_quantity, 0);

-- 4) Summary of the corrected quantities.
SELECT
    COUNT(*) AS listings_checked,
    SUM(l.available_quantity) AS total_available_quantity,
    SUM(l.initial_quantity) AS total_initial_quantity
FROM listings AS l;
