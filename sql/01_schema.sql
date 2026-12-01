-- CampusTradeDB schema for MySQL 8.0.30+
-- WARNING: Re-running this file drops and recreates the CampusTradeDB tables.

SET NAMES utf8mb4;
CREATE DATABASE IF NOT EXISTS CampusTradeDB
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;
USE CampusTradeDB;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS revenue_records;
DROP TABLE IF EXISTS listing_events;
DROP TABLE IF EXISTS comments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS listings;
DROP TABLE IF EXISTS categories;
DROP TABLE IF EXISTS users;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE users (
    user_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    username VARCHAR(50) NOT NULL,
    email VARCHAR(120) NOT NULL,
    user_group ENUM('UNDERGRADUATE','GRADUATE','FACULTY','STAFF','OTHER') NOT NULL DEFAULT 'OTHER',
    campus_zone VARCHAR(40) NULL,
    credit_score DECIMAL(5,2) NOT NULL DEFAULT 80.00,
    account_status ENUM('ACTIVE','SUSPENDED','CLOSED') NOT NULL DEFAULT 'ACTIVE',
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    UNIQUE KEY uq_users_username (username),
    UNIQUE KEY uq_users_email (email),
    KEY idx_users_group (user_group),
    KEY idx_users_credit (credit_score),
    CONSTRAINT chk_users_credit_score CHECK (credit_score BETWEEN 0 AND 100)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE categories (
    category_id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    category_name VARCHAR(60) NOT NULL,
    description VARCHAR(255) NULL,
    PRIMARY KEY (category_id),
    UNIQUE KEY uq_categories_name (category_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE listings (
    listing_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    seller_id BIGINT UNSIGNED NOT NULL,
    category_id INT UNSIGNED NOT NULL,
    title VARCHAR(150) NOT NULL,
    description TEXT NULL,
    condition_grade ENUM('LIKE_NEW','GOOD','FAIR','POOR') NOT NULL DEFAULT 'GOOD',
    price DECIMAL(10,2) NOT NULL,
    initial_quantity INT UNSIGNED NOT NULL DEFAULT 0,
    available_quantity INT UNSIGNED NOT NULL DEFAULT 0,
    listing_status ENUM('ACTIVE','SOLD','REMOVED') NOT NULL DEFAULT 'ACTIVE',
    avg_product_rating DECIMAL(3,2) NULL,
    image_url VARCHAR(500) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NULL DEFAULT NULL ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (listing_id),
    KEY idx_listings_seller (seller_id),
    KEY idx_listings_category_status (category_id, listing_status),
    KEY idx_listings_price (price),
    CONSTRAINT fk_listings_seller FOREIGN KEY (seller_id)
        REFERENCES users(user_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_listings_category FOREIGN KEY (category_id)
        REFERENCES categories(category_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_listings_price CHECK (price > 0),
    CONSTRAINT chk_listings_quantity CHECK (available_quantity <= initial_quantity),
    CONSTRAINT chk_listings_rating CHECK (avg_product_rating IS NULL OR avg_product_rating BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE orders (
    order_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    buyer_id BIGINT UNSIGNED NOT NULL,
    order_status ENUM('PENDING','PAID','COMPLETED','CANCELLED') NOT NULL DEFAULT 'PENDING',
    total_amount DECIMAL(12,2) NOT NULL DEFAULT 0.00,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    paid_at DATETIME NULL,
    completed_at DATETIME NULL,
    PRIMARY KEY (order_id),
    KEY idx_orders_buyer_status (buyer_id, order_status),
    KEY idx_orders_created (created_at),
    KEY idx_orders_status_paid (order_status, paid_at),
    CONSTRAINT fk_orders_buyer FOREIGN KEY (buyer_id)
        REFERENCES users(user_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_orders_total CHECK (total_amount >= 0),
    CONSTRAINT chk_orders_paid_timestamp CHECK (order_status NOT IN ('PAID','COMPLETED') OR paid_at IS NOT NULL),
    CONSTRAINT chk_orders_completed_timestamp CHECK (order_status <> 'COMPLETED' OR completed_at IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE order_items (
    item_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    order_id BIGINT UNSIGNED NOT NULL,
    listing_id BIGINT UNSIGNED NOT NULL,
    quantity INT UNSIGNED NOT NULL,
    unit_price DECIMAL(10,2) NOT NULL,
    line_total DECIMAL(12,2) NOT NULL,
    PRIMARY KEY (item_id),
    UNIQUE KEY uq_order_listing (order_id, listing_id),
    KEY idx_order_items_listing (listing_id),
    CONSTRAINT fk_order_items_order FOREIGN KEY (order_id)
        REFERENCES orders(order_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_order_items_listing FOREIGN KEY (listing_id)
        REFERENCES listings(listing_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_order_items_quantity CHECK (quantity > 0),
    CONSTRAINT chk_order_items_price CHECK (unit_price > 0 AND line_total >= 0),
    CONSTRAINT chk_order_items_total CHECK (line_total = ROUND(quantity * unit_price, 2))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- One review row may evaluate both the purchased listing and its seller.
-- order_id is NULL only for migrated legacy reviews whose exact transaction could not be verified.
CREATE TABLE comments (
    comment_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    reviewer_id BIGINT UNSIGNED NOT NULL,
    listing_id BIGINT UNSIGNED NOT NULL,
    seller_id BIGINT UNSIGNED NOT NULL,
    order_id BIGINT UNSIGNED NULL,
    product_rating TINYINT UNSIGNED NULL,
    seller_rating TINYINT UNSIGNED NULL,
    comment_text VARCHAR(1000) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (comment_id),
    UNIQUE KEY uq_comment_reviewer_order_listing (reviewer_id, order_id, listing_id),
    KEY idx_comments_listing (listing_id),
    KEY idx_comments_seller (seller_id),
    KEY idx_comments_created (created_at),
    CONSTRAINT fk_comments_reviewer FOREIGN KEY (reviewer_id)
        REFERENCES users(user_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_comments_listing FOREIGN KEY (listing_id)
        REFERENCES listings(listing_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_comments_seller FOREIGN KEY (seller_id)
        REFERENCES users(user_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_comments_order FOREIGN KEY (order_id)
        REFERENCES orders(order_id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT chk_comments_product_rating CHECK (product_rating IS NULL OR product_rating BETWEEN 1 AND 5),
    CONSTRAINT chk_comments_seller_rating CHECK (seller_rating IS NULL OR seller_rating BETWEEN 1 AND 5),
    CONSTRAINT chk_comments_has_rating CHECK (product_rating IS NOT NULL OR seller_rating IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE revenue_records (
    revenue_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    order_item_id BIGINT UNSIGNED NOT NULL,
    commission_rate DECIMAL(5,4) NOT NULL,
    gross_amount DECIMAL(12,2) NOT NULL,
    commission_amount DECIMAL(12,2) NOT NULL,
    recorded_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (revenue_id),
    UNIQUE KEY uq_revenue_order_item (order_item_id),
    KEY idx_revenue_recorded_at (recorded_at),
    CONSTRAINT fk_revenue_order_item FOREIGN KEY (order_item_id)
        REFERENCES order_items(item_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT chk_revenue_rate CHECK (commission_rate BETWEEN 0 AND 1),
    CONSTRAINT chk_revenue_amount CHECK (gross_amount >= 0 AND commission_amount >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE listing_events (
    event_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    listing_id BIGINT UNSIGNED NOT NULL,
    user_id BIGINT UNSIGNED NULL,
    event_type ENUM('IMPRESSION','VIEW','CLICK') NOT NULL,
    event_time DATETIME NOT NULL,
    PRIMARY KEY (event_id),
    KEY idx_events_listing_type_time (listing_id, event_type, event_time),
    KEY idx_events_time (event_time),
    CONSTRAINT fk_events_listing FOREIGN KEY (listing_id)
        REFERENCES listings(listing_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_events_user FOREIGN KEY (user_id)
        REFERENCES users(user_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- The schema contains eight normalized business tables. Authentication tokens and passwords
-- from the legacy web application are intentionally not migrated into this coursework schema.
