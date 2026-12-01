# CampusTradeDB Relational Schema

## 1. Entities and keys

| Table | Primary key | Important foreign keys | Main responsibility |
|---|---|---|---|
| `users` | `user_id` | — | Campus users, group, account status and cached credit score |
| `categories` | `category_id` | — | Controlled listing categories |
| `listings` | `listing_id` | `seller_id -> users`, `category_id -> categories` | Goods listings and current inventory |
| `orders` | `order_id` | `buyer_id -> users` | Order header, buyer, status and total |
| `order_items` | `item_id` | `order_id -> orders`, `listing_id -> listings` | One or more listing lines in an order, with price snapshots |
| `comments` | `comment_id` | `reviewer_id -> users`, `listing_id -> listings`, `seller_id -> users`, optional `order_id -> orders` | Product and seller ratings |
| `revenue_records` | `revenue_id` | unique `order_item_id -> order_items` | Platform commission per paid order item |
| `listing_events` | `event_id` | `listing_id -> listings`, optional `user_id -> users` | Impression, view and click events |

## 2. Relationship cardinalities

- One user can publish many listings; each listing has exactly one seller.
- One category can classify many listings; each listing belongs to one category.
- One user can place many orders; each order has exactly one buyer.
- One order contains one or more order items; each order item belongs to one order.
- One listing can appear in many order items over time; each order item refers to one listing.
- One user can write many comments and can receive many seller ratings.
- One listing can receive many comments and many listing events.
- One order item can generate zero or one revenue record; `revenue_records.order_item_id` is UNIQUE.
- A comment may optionally reference the transaction that enabled the review. Imported legacy comments have a NULL `order_id` because their exact order could not be reliably established.
- An event may be anonymous; `listing_events.user_id` is nullable.

## 3. Normalization rationale

### First Normal Form (1NF)

All fields store atomic values. Repeating product rows are not packed into an order column; they are represented as separate `order_items` rows. Event occurrences are also stored one per row.

### Second Normal Form (2NF)

Every table uses a single-column primary key. Non-key attributes depend on the whole primary key. The many-to-many relationship between orders and listings is resolved through `order_items`.

### Third Normal Form (3NF)

Category names are stored in `categories`, not repeated as free-text listing attributes. User group, seller identity and listing identity are referenced through foreign keys. The schema does not store `credit_level` as a second user attribute because it is functionally derived from `credit_score`; the `fn_get_credit_level()` function returns it when needed.

Some operational aggregates are intentionally cached: `orders.total_amount`, `listings.avg_product_rating`, `users.credit_score`, and listing inventory counters. Stored procedures/triggers maintain these values, and validation queries check their consistency.

## 4. Constraints and business rules

1. Email and username are unique.
2. Listing price is positive; available quantity cannot exceed initial quantity.
3. Order item quantity must be positive; `line_total = quantity * unit_price`.
4. Buyer and seller must be different users.
5. A listing must be ACTIVE and have sufficient stock before an order item is inserted.
6. A PENDING order reserves inventory. Cancelling a PENDING order restores inventory.
7. Payment changes an order from PENDING to PAID; the revenue trigger creates one commission record per order item.
8. PAID orders can move to COMPLETED. CANCELLED and COMPLETED are terminal states.
9. New reviews with an `order_id` must match a PAID/COMPLETED order item bought by the reviewer.
10. A comment's `seller_id` must match the owner of its listing.
11. Seller credit score is `ROUND(AVG(seller_rating) * 20, 2)`; if the seller has no seller ratings, the default is 80.
12. Platform commission is 5% in this coursework build. Change the rate in the revenue trigger if the project adopts another policy.
13. Listings with order history are soft-removed; comments and browsing events are deleted by `sp_remove_listing`, while historical order references remain intact.
