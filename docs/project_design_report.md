# CampusTradeDB: A Relational Database for a Campus Second-Hand Trading Platform

## 1. Project Overview

CampusTradeDB is a MySQL relational database designed to support a campus second-hand marketplace. It stores users, categories, goods listings, orders, order line items, comments, platform commission records, and listing exposure events. The database supports operational workflows and analytical queries for buyers, sellers, pricing, user groups, seller reputation, listing promotion, and platform revenue.

The main design objective is to move beyond a basic CRUD schema and provide referential integrity, normalized order data, inventory validation, automatic rating aggregation, commission generation, and analysis-ready event data.

## 2. Scope and assumptions

- DBMS: MySQL 8.0.30 or later.
- Currency: sample monetary values are illustrative; the project does not bind to a real payment provider.
- Platform commission: 5% per paid order item for this coursework implementation.
- Order lifecycle: `PENDING -> PAID -> COMPLETED`; a PENDING order may instead become `CANCELLED`.
- Stock is reserved when an order item is inserted into a PENDING order. Cancelling a PENDING order restores that stock.
- A buyer cannot purchase their own listing.
- A review may rate both a listing and its seller. A new review tied to an order must match a PAID or COMPLETED order item bought by the reviewer.
- The sample data contains anonymized and synthetic fields, documented in `data_migration_notes.md`.

## 3. Conceptual model

The conceptual model includes eight entities: Users, Categories, Listings, Orders, Order_Items, Comments, Revenue_Records, and Listing_Events. Users have two business roles: buyer and seller. A user may publish many listings and place many orders. Each order contains one or more order items, and each order item references a listing and snapshots the unit price at purchase time. Comments connect reviewers with listings and listing owners. Paid order items generate platform revenue records. Listing events record impressions, views, and clicks.

See `../diagrams/campustradedb_erd.mmd` for the EER diagram source.

## 4. Relational design and normalization

The logical relational schema is documented in `relational_schema.md`. The core order relationship is decomposed into `orders` and `order_items`, allowing one order to include multiple listings. `categories` is separated from `listings`, preventing category descriptions from being repeated in each product row. All tables have single-column primary keys and declared foreign keys. Important domain rules are enforced with CHECK constraints, unique indexes, stored procedures, and triggers.

A few aggregate fields are stored as controlled caches for operational convenience: order total, seller credit score, listing average product rating, and inventory counters. Procedures/triggers keep these aggregates synchronized; the validation script checks the key invariants.

## 5. SQL programmable objects

### Functions

- `fn_calculate_commission(amount, rate)`: calculates rounded platform commission.
- `fn_get_credit_level(score)`: maps a numeric credit score to EXCELLENT, GOOD, FAIR, or NEEDS_IMPROVEMENT.

### Triggers

- `trg_order_items_bi_stock`: validates order/listing state, prevents self-purchase, and atomically reserves available inventory.
- `trg_orders_bu_validate`: enforces legal status transitions and timestamps.
- `trg_orders_au_revenue_and_stock`: creates revenue records when an order becomes PAID/COMPLETED and restores stock if a PENDING order is cancelled.
- `trg_comments_bi_validate` and `trg_comments_bu_validate`: validate reviewer, listing owner and optional order provenance.
- `trg_comments_ai_refresh_ratings`, `trg_comments_au_refresh_ratings`, and `trg_comments_ad_refresh_ratings`: refresh seller credit and listing average ratings after review changes.

### Stored procedures

- `sp_place_order`: creates a PENDING order and first order item in a transaction.
- `sp_add_order_item`: adds another listing to a PENDING order and refreshes the order total.
- `sp_pay_order`: marks a PENDING order as PAID; the revenue trigger generates commission records.
- `sp_complete_order`: marks a PAID order as COMPLETED.
- `sp_cancel_order`: cancels a PENDING order; the stock trigger restores inventory.
- `sp_add_review`: records a transaction-backed review.
- `sp_remove_listing`: removes comments and exposure events, then soft-removes listings with order history or physically deletes unused listings.
- `sp_refresh_all_scores`: rebuilds cached seller credit and listing product ratings.

## 6. Analytical queries

The query file addresses the project's planned analyses:

1. Most active buyers by paid order count, purchased units and spending.
2. Most active sellers by listings, paid orders, units sold and gross sales.
3. Category popularity and category-specific price distribution, including fixed USD price bands for dashboard comparison.
4. Trading activity and spending across undergraduate, graduate, faculty and staff groups.
5. The relationship between seller review ratings and stored credit scores.
6. Competitive-price listings with below-category-average exposure but at least one successful order.
7. Platform revenue by month.
8. Platform revenue by category.
9. Impression-to-view and view-to-click funnel metrics.

The low-exposure query is a promotion-screening heuristic, not proof that low exposure caused or will cause purchases. Its price index uses the average active-listing price within the same category, and it requires observed paid demand.

## 7. Testing strategy

`06_validation.sql` reports row counts and checks:

- order totals equal the sum of order item line totals;
- every PAID/COMPLETED order item has one revenue record;
- PENDING orders do not have revenue records;
- revenue commission amounts equal 5% of gross amounts;
- listing inventory equals initial stock less currently reserved/sold order quantities;
- seller credit scores and listing average ratings match the comment aggregates;
- foreign-key joins do not reveal orphaned rows.

`07_demo_workflow.sql` is an optional state-changing demonstration. It creates a two-item order, pays it, completes it, adds a review, and displays the resulting inventory, revenue, and credit updates. Run it only after the database has been built and validated.

## 8. Limitations and future improvements

- The data set is a coursework sample, not a production data set; user groups, categories, titles and exposure events include synthetic values.
- The 5% commission is a project assumption and should be configurable for a real platform.
- The current model does not include payment gateways, refunds, shipping, dispute handling, messaging, moderation, or a separate seller payout ledger.
- A production deployment should use authentication services, password hashing, role-based authorization, privacy controls, and a secure application layer. Authentication tokens/passwords from the legacy project are intentionally excluded from this database coursework package.
- With larger event volumes, date partitioning and a dedicated analytics warehouse may become appropriate.
