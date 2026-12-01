# Deployment checklist

## Before pushing to GitHub
- [ ] Confirm the repo contains no `.env` file or real database password.
- [ ] Edit `dashboard/frontend/config.js` with the deployed HTTPS API URL before enabling the public page.
- [ ] Keep the API database account read-only.

## Cloud setup
- [ ] Provision a cloud MySQL 8 database.
- [ ] Import `CampusTradeDB_build_all.sql` into the cloud database.
- [ ] Run `sql/08_repair_inventory.sql` after importing the seed data.
- [ ] Run `sql/06_validation.sql` and confirm PASS.
- [ ] Deploy `dashboard/backend` as a FastAPI service.
- [ ] Set DB environment variables in the API provider dashboard.
- [ ] Set `CORS_ORIGINS` to the exact GitHub Pages origin.
- [ ] Check `/api/health` and `/api/dashboard` over HTTPS.
- [ ] Set GitHub Pages source to GitHub Actions.
- [ ] Push changes and verify the published dashboard.

## Important
The existing MySQL database on the Mac is local-only. A deployed API cannot read it while the laptop is offline or behind a private network. Cloud hosting requires a separate cloud MySQL instance and an explicit import/migration. There is no automatic sync between local and cloud databases in this starter.
