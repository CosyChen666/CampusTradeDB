# Legacy Data Migration Notes

## 1. Source

The starting point was the `software-db.sql` file in `CourseDesign-main.zip`. It contained six legacy tables: `user`, `goods`, `order`, `comment`, `profit`, and `currentuser`.

The source snapshot contained:

| Legacy table | Source rows |
|---|---:|
| `user` | 48 |
| `goods` | 78 |
| `order` | 348 |
| `comment` | 50 |
| `profit` | 183 |
| `currentuser` | 10 |

## 2. Data-quality findings

The original SQL did not enforce foreign keys. A consistency check found:

- 39 order rows referenced buyer IDs absent from the legacy `user` table. The missing IDs were 41, 42, 43, 47, 48, 49, and 50.
- 9 order rows referenced listing ID 1, which was absent from `goods`.
- 302 order rows stored a seller ID that did not match the owner recorded by the referenced `goods` row.
- The legacy user table contained 5 duplicate email occurrences and 6 duplicate phone occurrences.
- 8 rows were duplicates in the old `profit` data when grouped by order ID; the profit amounts also reflected inconsistent commission logic (1% in the SQL trigger/function path versus 2% in the Java API path).
- Legacy order quantities and amounts were not consistently reconcilable with the listing prices and quantities. For example, some orders recorded quantities from 20 to 200 while the matching goods rows used a different price/stock pattern.
- `currentuser` stored historical authentication tokens. These are not business transaction data and were not copied.

## 3. Transformation rules

| Area | Migration rule | Reason |
|---|---|---|
| User identifiers | Preserve available legacy user IDs | Keeps relationships traceable |
| User identity fields | Replace names and emails with `student_###` and `student_###@campus.example`; omit phone and password fields | Avoid carrying personal/contact data and weak demo passwords into the coursework schema |
| User groups | Assign deterministic synthetic groups: undergraduate, graduate, faculty, staff | The legacy schema did not contain this analysis dimension |
| Campus zone | Generate a synthetic campus zone | The original address values were not needed for the database analysis |
| Listing identifiers | Preserve legacy `gId` as `listing_id` | Maintains listing traceability |
| Category | Assign listings across eight categories using a reproducible balanced mapping | The legacy goods table had no category attribute |
| Listing titles/descriptions | Replace repetitive placeholder titles with category-specific demo titles and descriptions | Makes category and price analysis interpretable |
| Listing prices | Preserve the four ordinary source price tiers as relative tiers, then map them to category-appropriate demo prices; the two extreme admin/demo listings remain archived and excluded from active analysis | Avoids allowing placeholder prices to distort analytics |
| Listing ID 1 | Map its legacy order/comment references to valid listing ID 2 | Listing ID 1 did not exist in the source goods table |
| Buyer IDs | Keep valid buyer IDs; replace missing or self-purchase buyer references with a valid synthetic user ID different from the seller | Restores referential integrity and prevents self-purchase |
| Seller IDs | Derive seller ID from `listings.seller_id` rather than the inconsistent seller value on the old order row | The listing owner is the authoritative seller |
| Order status | Map old payment flag 1 to `PAID` and 0 to `PENDING` | The original column comment described a payment status, not fulfillment status |
| Legacy order line | Convert each legacy order into one order item with quantity 1 and the cleaned listing price as the historical unit-price snapshot | The old quantity/amount combination could not be reconciled consistently |
| Multi-item order examples | Add six explicitly synthetic multi-line orders, each with three item rows | Demonstrates the normalized `Orders` 1:N `Order_Items` relationship |
| Comments | Preserve 50 comment texts and both legacy ratings; repair reviewer/listing references and derive the seller from the listing | Maintains review examples without retaining broken references |
| Review transaction reference | Leave `order_id` NULL for imported comments because the original sample cannot reliably prove an exact matching transaction | Avoids fabricating transaction provenance |
| Platform revenue | Do not copy old `profit` rows; regenerate revenue once per paid order item at a single configurable project rate of 5% | Removes duplicate and inconsistent commission values |
| Listing events | Generate synthetic impression/view/click events; four listings are intentionally low-exposure examples for the promotion analysis | The legacy schema contained no exposure or browsing history |

**Important:** Generated user groups, listing categories/titles, category-normalized prices, campus zones, six multi-line orders, and listing events are synthetic coursework data. They are not facts recovered from the original project.

## 4. Resulting seed dataset

| New table | Rows |
|---|---:|
| `users` | 48 |
| `categories` | 8 |
| `listings` | 78 |
| `orders` | 354 |
| `order_items` | 366 |
| `comments` | 50 |
| `revenue_records` | 195 |
| `listing_events` | 8,405 |

The resulting `orders` rows consist of 171 PENDING legacy orders, 177 PAID legacy orders, and 6 synthetic COMPLETED multi-item orders. Revenue records are generated for the 177 paid legacy orders and the 18 items within the six synthetic completed orders, giving 195 revenue records.

## 5. Audit files

- `data/legacy_listing_migration_audit.csv`: source listing ID, source seller ID, new category/title/price, and inventory transformation.
- `data/legacy_order_migration_audit.csv`: source quantity/amount alongside mapped listing/buyer/seller and the normalized order line.
- `data/legacy_comment_migration_audit.csv`: source and corrected reviewer/listing/seller identifiers.
- `data/migration_manifest.json`: source and destination row counts plus data-quality findings.

No legacy email addresses, phone numbers, passwords, or authentication tokens are included in these audit files.
