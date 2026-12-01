# CampusTradeDB Test Plan

This checklist is intended for MySQL 8.0.30+ after running `CampusTradeDB_build_all.sql`.

## 1. Seed-data integrity

| ID | Test | Execution | Expected result |
|---|---|---|---|
| T01 | Row counts | Run `sql/06_validation.sql` | 48 users, 8 categories, 78 listings, 354 orders, 366 order items, 50 comments, 195 revenue records, 8,405 listing events |
| T02 | Order totals | Run `sql/06_validation.sql` | Every `orders.total_amount` equals the sum of its `order_items.line_total` values |
| T03 | Foreign-key integrity | Run `sql/06_validation.sql` | Zero orphan references |
| T04 | Inventory reconciliation | Run `sql/06_validation.sql` | Available stock equals initial stock less quantities reserved by PENDING/PAID/COMPLETED orders |
| T05 | Revenue reconciliation | Run `sql/06_validation.sql` | Every PAID/COMPLETED order item has one revenue row; commission rate is 5%; no PENDING order has revenue |
| T06 | Rating reconciliation | Run `sql/06_validation.sql` | Seller credit and listing average product ratings match the comments |

## 2. Business-rule tests

Run the successful end-to-end example in `sql/07_demo_workflow.sql` first. It creates a two-item order, pays it, completes it, and submits a review. The expected result is two revenue rows at 5%, lower available inventory for both listings, a COMPLETED order, and refreshed seller credit/product rating.

The following negative/edge tests can be run individually in a test copy of the database. A deliberate `SIGNAL SQLSTATE '45000'` error is the expected result for rejected operations.

| ID | Test | Suggested action | Expected result |
|---|---|---|---|
| T07 | Insufficient stock | Call `sp_place_order` with a quantity greater than the listing's `available_quantity` | Procedure fails with `Insufficient available quantity`; no order is committed and stock is unchanged |
| T08 | Self-purchase | Call `sp_place_order` using the listing owner's `user_id` as buyer | Procedure fails; no order is committed |
| T09 | Add item after payment | Call `sp_add_order_item` for an order that is already PAID | Procedure fails because only PENDING orders accept new items |
| T10 | Cancel pending order | Create a valid order with `sp_place_order`, then call `sp_cancel_order` | Status becomes CANCELLED and reserved stock is restored |
| T11 | Complete unpaid order | Call `sp_complete_order` on a PENDING order | Procedure fails; order remains PENDING |
| T12 | Review without matching purchase | Call `sp_add_review` with an order that does not contain the listing or was not bought by the reviewer | Trigger rejects the review |
| T13 | Review seller mismatch | Insert a comment where `seller_id` differs from the listing owner | Trigger rejects the comment |
| T14 | Remove listing with history | Call `sp_remove_listing` for a listing referenced by order items | Listing is marked REMOVED; order history remains; comments/events are removed |
| T15 | Remove unused listing | Call `sp_remove_listing` for a listing with no order items | Listing and its comments/events are deleted |

## 3. Notes

- Run destructive tests only on a disposable copy of the database. `sp_remove_listing` deliberately changes or deletes data.
- `sql/06_validation.sql` is the read-only integrity test for the original seeded state. Run it before the optional state-changing demo.
- `sql/07_demo_workflow.sql` changes the database by design. Re-run `CampusTradeDB_build_all.sql` to restore the original sample state.
- These tests validate the coursework database rules; they are not a substitute for load testing, concurrency testing, payment-provider tests, or a production security review.
