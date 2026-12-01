# CampusTradeDB Dashboard expansion (v1.1)

This update extends the existing working dashboard. It does not change the MySQL schema or modify local database records.

## Added

1. **Marketplace price distribution**
   - Adds an API query to `/api/dashboard` named `price_distribution`.
   - Displays per-category listing price counts in fixed USD bands: `<25`, `25–49.99`, `50–99.99`, `100–249.99`, and `>=250`.
   - Displays minimum, average and maximum non-removed listing prices.
   - Adds the same band counts to Q3 in `sql/05_analysis_queries.sql` so the dashboard and standalone analysis query are consistent.

2. **Database Design section**
   - Displays the EER diagram.
   - Summarizes all eight relational tables, their keys, relationship cardinalities, 1NF/2NF/3NF rationale, and selected constraints.

3. **Business Logic & Testing section**
   - Documents the two functions, eight triggers and ten stored procedures from `sql/02_functions_triggers_procedures.sql`.
   - Displays T01–T06 as locally confirmed baseline integrity validation (the user reported PASS after the inventory repair).
   - Displays T07–T15 as defined business-rule test cases, not as tests already executed.

## Local update on macOS with Conda

1. Stop the current FastAPI and static frontend servers with `Control + C`.
2. Keep a copy of `dashboard/backend/.env`. The ZIP intentionally does not include credentials.
3. Extract the updated project ZIP.
4. Copy your saved `.env` into the updated `CampusTradeDB/dashboard/backend/` directory.
5. Activate your existing Conda environment and run `python -m pip install -r dashboard/backend/requirements.txt` if needed.
6. Start the API from `dashboard/backend/` after loading `.env`:

   ```bash
   set -a
   source .env
   set +a
   python -m uvicorn main:app --reload --host 127.0.0.1 --port 8000
   ```

7. In a second terminal, serve `dashboard/frontend/`:

   ```bash
   python -m http.server 5500 --bind 127.0.0.1
   ```

8. Open `http://127.0.0.1:5500` and verify the new Marketplace price panel, Database Design and Business Logic & Testing sections.

Do **not** rerun `CampusTradeDB_build_all.sql` for this dashboard update. The local MySQL database is unchanged.
