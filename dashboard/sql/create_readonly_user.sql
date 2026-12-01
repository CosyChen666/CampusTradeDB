-- Run this manually in MySQL Workbench as an administrator.
-- Replace the placeholder password before executing. Do NOT commit the real password.
CREATE USER IF NOT EXISTS 'campus_dashboard'@'%' IDENTIFIED BY 'REPLACE_WITH_A_LONG_RANDOM_PASSWORD';
GRANT SELECT ON CampusTradeDB.* TO 'campus_dashboard'@'%';
FLUSH PRIVILEGES;

-- Verify the granted permissions:
SHOW GRANTS FOR 'campus_dashboard'@'%';
