# CampusTradeDB Analytics Dashboard

A read-only analytics dashboard that queries the existing CampusTradeDB MySQL database through a FastAPI backend. The page refreshes automatically every 60 seconds and has a manual refresh button. The expanded interface includes category price-band distribution, a Database Design section (EER, schema, relationships and normalization), and a Business Logic & Testing section (functions, triggers, procedures and validation evidence).

## Architecture

- `frontend/`: static dashboard (HTML/CSS/JavaScript + Chart.js), suitable for GitHub Pages.
- `backend/`: FastAPI JSON API; performs SELECT-only queries against MySQL.
- `sql/create_readonly_user.sql`: creates a restricted MySQL account for the API.

GitHub Pages hosts static files only. It does not run Python/FastAPI or MySQL. Deploy the API and MySQL database to a server/database provider, then point the frontend to the API URL. GitHub Pages documentation: https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages

## 1. Local run on macOS

### A. Create a read-only database account

In MySQL Workbench, open `dashboard/sql/create_readonly_user.sql`. Replace `REPLACE_WITH_A_LONG_RANDOM_PASSWORD` with a strong password and execute as an administrator. Do not reuse the MySQL root password and do not commit this file with the real password.

### B. Start the API

The project can run in an existing Anaconda/Conda environment (no `venv` is required):

```bash
conda activate YOUR_CONDA_ENV
cd CampusTradeDB/dashboard/backend
python -m pip install -r requirements.txt
cp .env.example .env
```

Edit `.env` with the local MySQL connection information. Then export the values and run the API:

```bash
set -a
source .env
set +a
python -m uvicorn main:app --reload --host 127.0.0.1 --port 8000
```

Check `http://127.0.0.1:8000/api/health` and `http://127.0.0.1:8000/docs`.

### C. Open the frontend

In a second Terminal window:

```bash
cd CampusTradeDB/dashboard/frontend
python -m http.server 5500 --bind 127.0.0.1
```

Open `http://127.0.0.1:5500`. `config.js` is set to the local API by default.

## 2. Deploy the frontend to GitHub Pages

The repository includes `.github/workflows/pages.yml` at the repository root. Push the repository to GitHub on branch `main`, then:

1. Open repository **Settings → Pages**.
2. Under **Build and deployment**, choose **GitHub Actions** as the source.
3. Before deploying, edit `dashboard/frontend/config.js` and set `CAMPUS_TRADE_API_BASE` to the public HTTPS URL of your deployed API (no trailing slash).
4. Commit and push. The workflow publishes `dashboard/frontend` to GitHub Pages.

GitHub's workflow guide: https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages

## 3. Deploy the API and MySQL

One practical option is Railway for both the FastAPI service and MySQL, with GitHub Pages for the frontend:

1. Push this repository to GitHub.
2. In Railway, create a project and add a MySQL database service.
3. Connect MySQL Workbench to the Railway MySQL service using its **public TCP proxy** temporarily for the import (Railway MySQL is private by default; enabling public TCP access may incur network egress charges).
4. Import the project's `CampusTradeDB_build_all.sql`.
5. Run `sql/08_repair_inventory.sql`, then run `sql/06_validation.sql` and confirm PASS. The cloud DB is separate from your Mac database; it does not synchronize automatically.
6. In the same Railway project, add an API service from the same GitHub repository. Set its **Root Directory** to `/dashboard/backend`, build command to `pip install -r requirements.txt`, and start command to `uvicorn main:app --host 0.0.0.0 --port $PORT`.
7. Create a dedicated `campus_dashboard` user by running `dashboard/sql/create_readonly_user.sql` in the cloud database (replace the placeholder with a strong password first).
8. Set environment variables on the API service. Railway's MySQL service exposes `MYSQLHOST`, `MYSQLPORT`, `MYSQLUSER`, `MYSQLPASSWORD`, and `MYSQLDATABASE`; map them into the API's expected names using Railway variable references:
   - `MYSQL_HOST` = `${{MySQL.MYSQLHOST}}`
   - `MYSQL_PORT` = `${{MySQL.MYSQLPORT}}`
   - `MYSQL_DATABASE` = `CampusTradeDB`
   - `MYSQL_USER` = the dedicated `campus_dashboard` read-only user you create in the database (not the root user)
   - `MYSQL_PASSWORD` = that read-only user's password
   - `MYSQL_SSL` = `false` for same-project private networking unless the provider requires TLS
   - `CORS_ORIGINS` = the exact GitHub Pages origin, e.g. `https://OWNER.github.io` (origin only; no repository path)
9. Use Railway's private networking/reference variables so the API connects to MySQL internally. Disable public access on MySQL after the import if no longer needed.
10. Generate a public HTTPS domain for the API. Test `/api/health` and `/api/dashboard`.
11. Set the API URL in `dashboard/frontend/config.js`, commit, and push. GitHub Actions republishes the frontend.

Railway's current docs describe MySQL provisioning and service deployment from GitHub:
- https://docs.railway.com/databases/mysql
- https://docs.railway.com/services
- https://railway.com/guides/fastapi

## Security notes

- Never commit `.env`, MySQL passwords, database URLs, or production secrets.
- Never use the MySQL `root` account from the API.
- The API is intentionally read-only; it returns aggregate and pseudonymous dashboard data, not emails or authentication credentials.
- CORS is not authentication. For a public coursework demo, use a SELECT-only DB account and avoid exposing private data. For a production service, add API authentication and stricter network controls.
- The dashboard polls the API every 60 seconds; it is near-real-time polling, not WebSocket streaming. Changes in MySQL appear on the next refresh. For a course demo, this is usually sufficient; you can change `CAMPUS_TRADE_REFRESH_MS` in `frontend/config.js` if you want a different refresh interval.

## Current limitations

- This dashboard is an analytics interface, not a buyer/seller transaction frontend.
- The charts use Chart.js from jsDelivr CDN.
- The sample dataset is anonymized/synthetic as described in the parent project's `docs/data_migration_notes.md`.


## Dashboard modules

- **Overview:** platform KPIs and marketplace health.
- **Marketplace:** category performance, buyer segments and a category-level price histogram. The fixed USD bands are under 25, 25–49.99, 50–99.99, 100–249.99 and 250+.
- **User insights:** most active buyers/sellers, review ratings and credit scores.
- **Revenue:** monthly and category-level commission revenue.
- **Promotion opportunities:** listings meeting the low-price-index / below-average-exposure / observed-sales screening heuristic.
- **Database design:** EER image, eight table summaries, cardinalities, normalization rationale and selected integrity constraints.
- **Business logic & testing:** two functions, eight triggers, ten procedures, baseline validation status and the T01–T15 test plan.

The displayed baseline validation badge reflects the local `06_validation.sql` PASS result reported during development; it is not a live re-execution of the test suite. T07–T15 are documented business-rule tests and should be individually run against a disposable database copy before claiming they passed.
