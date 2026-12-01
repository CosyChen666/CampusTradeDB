"""Read-only analytics API for CampusTradeDB.

All database credentials are provided via environment variables. The API only
runs SELECT statements and never exposes user email or other account details.
"""
from __future__ import annotations

import os
from datetime import date, datetime
from decimal import Decimal
from typing import Any

import pymysql
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

APP_NAME = "CampusTradeDB Analytics API"

app = FastAPI(
    title=APP_NAME,
    description="Read-only dashboard API for CampusTradeDB MySQL analytics.",
    version="1.0.0",
)

origins_raw = os.getenv("CORS_ORIGINS", "http://127.0.0.1:5500,http://localhost:5500,http://127.0.0.1:8000")
allowed_origins = [item.strip() for item in origins_raw.split(",") if item.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins or ["http://localhost:5500"],
    allow_credentials=False,
    allow_methods=["GET"],
    allow_headers=["*"],
)


def db_connection():
    required = ["MYSQL_HOST", "MYSQL_USER", "MYSQL_PASSWORD"]
    missing = [name for name in required if not os.getenv(name)]
    if missing:
        raise RuntimeError("Missing database environment variables: " + ", ".join(missing))

    ssl_enabled = os.getenv("MYSQL_SSL", "false").lower() in {"1", "true", "yes"}
    options: dict[str, Any] = {
        "host": os.environ["MYSQL_HOST"],
        "port": int(os.getenv("MYSQL_PORT", "3306")),
        "user": os.environ["MYSQL_USER"],
        "password": os.environ["MYSQL_PASSWORD"],
        "database": os.getenv("MYSQL_DATABASE", "CampusTradeDB"),
        "charset": "utf8mb4",
        "cursorclass": pymysql.cursors.DictCursor,
        "connect_timeout": 8,
        "read_timeout": 20,
        "write_timeout": 10,
        "autocommit": True,
    }
    if ssl_enabled:
        options["ssl"] = {}
    return pymysql.connect(**options)


def json_safe(value: Any) -> Any:
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, dict):
        return {key: json_safe(val) for key, val in value.items()}
    if isinstance(value, (list, tuple)):
        return [json_safe(item) for item in value]
    return value


def query_one(cursor, sql: str, params=None) -> dict[str, Any]:
    cursor.execute(sql, params or ())
    return cursor.fetchone() or {}


def query_all(cursor, sql: str, params=None) -> list[dict[str, Any]]:
    cursor.execute(sql, params or ())
    return cursor.fetchall()


@app.get("/api/health")
def health():
    try:
        connection = db_connection()
        try:
            with connection.cursor() as cursor:
                row = query_one(cursor, "SELECT DATABASE() AS database_name, VERSION() AS mysql_version")
            return {"status": "ok", "database": row.get("database_name"), "mysql_version": row.get("mysql_version")}
        finally:
            connection.close()
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"Database unavailable: {type(exc).__name__}: {exc}")


@app.get("/api/dashboard")
def dashboard():
    """Return all dashboard panels from one read-only database connection."""
    try:
        connection = db_connection()
        try:
            with connection.cursor() as cur:
                summary = query_one(cur, """
                    SELECT
                        (SELECT COUNT(*) FROM users WHERE account_status = 'ACTIVE') AS active_users,
                        (SELECT COUNT(*) FROM listings) AS total_listings,
                        (SELECT COUNT(*) FROM listings WHERE listing_status = 'ACTIVE') AS active_listings,
                        (SELECT COUNT(*) FROM orders) AS total_orders,
                        (SELECT COUNT(*) FROM orders WHERE order_status IN ('PAID','COMPLETED')) AS successful_orders,
                        (SELECT COUNT(DISTINCT buyer_id) FROM orders WHERE order_status IN ('PAID','COMPLETED')) AS active_buyers,
                        (SELECT COALESCE(SUM(total_amount),0) FROM orders WHERE order_status IN ('PAID','COMPLETED')) AS gross_sales,
                        (SELECT COALESCE(SUM(commission_amount),0) FROM revenue_records) AS platform_revenue,
                        (SELECT COUNT(*) FROM listing_events WHERE event_type='IMPRESSION') AS total_impressions,
                        (SELECT AVG(credit_score) FROM users WHERE account_status='ACTIVE') AS average_credit_score
                """)

                buyers = query_all(cur, """
                    SELECT u.user_id, u.username, u.user_group,
                           COUNT(DISTINCT o.order_id) AS paid_order_count,
                           COALESCE(SUM(oi.quantity),0) AS purchased_units,
                           ROUND(COALESCE(SUM(oi.line_total),0),2) AS total_spending,
                           ROUND(AVG(o.total_amount),2) AS average_order_value
                    FROM users u
                    JOIN orders o ON o.buyer_id=u.user_id
                    JOIN order_items oi ON oi.order_id=o.order_id
                    WHERE o.order_status IN ('PAID','COMPLETED')
                    GROUP BY u.user_id,u.username,u.user_group
                    ORDER BY paid_order_count DESC,total_spending DESC
                    LIMIT 10
                """)

                sellers = query_all(cur, """
                    SELECT u.user_id AS seller_id,u.username AS seller_name,u.user_group,u.credit_score,
                           CASE WHEN u.credit_score>=90 THEN 'Excellent'
                                WHEN u.credit_score>=80 THEN 'Good'
                                WHEN u.credit_score>=60 THEN 'Average' ELSE 'Poor' END AS credit_level,
                           COALESCE(ls.total_listings,0) AS total_listings,
                           COALESCE(ls.active_listings,0) AS active_listings,
                           COALESCE(ss.paid_order_count,0) AS paid_order_count,
                           COALESCE(ss.sold_units,0) AS sold_units,
                           COALESCE(ss.gross_sales,0) AS gross_sales
                    FROM users u
                    LEFT JOIN (
                        SELECT seller_id,COUNT(*) AS total_listings,
                               SUM(listing_status='ACTIVE') AS active_listings
                        FROM listings GROUP BY seller_id
                    ) ls ON ls.seller_id=u.user_id
                    LEFT JOIN (
                        SELECT l.seller_id,COUNT(DISTINCT o.order_id) AS paid_order_count,
                               SUM(oi.quantity) AS sold_units,SUM(oi.line_total) AS gross_sales
                        FROM listings l JOIN order_items oi ON oi.listing_id=l.listing_id
                        JOIN orders o ON o.order_id=oi.order_id
                        WHERE o.order_status IN ('PAID','COMPLETED')
                        GROUP BY l.seller_id
                    ) ss ON ss.seller_id=u.user_id
                    WHERE ls.total_listings IS NOT NULL
                    ORDER BY paid_order_count DESC,gross_sales DESC
                    LIMIT 10
                """)

                categories = query_all(cur, """
                    SELECT c.category_name,COUNT(DISTINCT l.listing_id) AS listing_count,
                           SUM(l.listing_status='ACTIVE') AS active_listing_count,
                           COALESCE(s.sold_units,0) AS sold_units,
                           COALESCE(s.paid_order_count,0) AS paid_order_count,
                           ROUND(AVG(CASE WHEN l.listing_status<>'REMOVED' THEN l.price END),2) AS average_list_price
                    FROM categories c
                    LEFT JOIN listings l ON l.category_id=c.category_id
                    LEFT JOIN (
                        SELECT l2.category_id,SUM(oi.quantity) AS sold_units,
                               COUNT(DISTINCT o.order_id) AS paid_order_count
                        FROM listings l2 JOIN order_items oi ON oi.listing_id=l2.listing_id
                        JOIN orders o ON o.order_id=oi.order_id
                        WHERE o.order_status IN ('PAID','COMPLETED')
                        GROUP BY l2.category_id
                    ) s ON s.category_id=c.category_id
                    GROUP BY c.category_id,c.category_name,s.sold_units,s.paid_order_count
                    ORDER BY sold_units DESC,listing_count DESC
                """)

                price_distribution = query_all(cur, """
                    SELECT c.category_name,
                           COUNT(l.listing_id) AS listing_count,
                           ROUND(MIN(l.price),2) AS min_price,
                           ROUND(AVG(l.price),2) AS average_price,
                           ROUND(MAX(l.price),2) AS max_price,
                           SUM(CASE WHEN l.price < 25 THEN 1 ELSE 0 END) AS band_under_25,
                           SUM(CASE WHEN l.price >= 25 AND l.price < 50 THEN 1 ELSE 0 END) AS band_25_49,
                           SUM(CASE WHEN l.price >= 50 AND l.price < 100 THEN 1 ELSE 0 END) AS band_50_99,
                           SUM(CASE WHEN l.price >= 100 AND l.price < 250 THEN 1 ELSE 0 END) AS band_100_249,
                           SUM(CASE WHEN l.price >= 250 THEN 1 ELSE 0 END) AS band_250_plus
                    FROM categories c
                    LEFT JOIN listings l
                      ON l.category_id = c.category_id
                     AND l.listing_status <> 'REMOVED'
                    GROUP BY c.category_id, c.category_name
                    ORDER BY c.category_name
                """)

                user_groups = query_all(cur, """
                    SELECT u.user_group,COUNT(DISTINCT o.buyer_id) AS active_buyer_count,
                           COUNT(DISTINCT o.order_id) AS paid_order_count,
                           COALESCE(SUM(oi.quantity),0) AS purchased_units,
                           ROUND(COALESCE(SUM(oi.line_total),0),2) AS total_spending,
                           ROUND(AVG(o.total_amount),2) AS average_order_value
                    FROM users u
                    LEFT JOIN orders o ON o.buyer_id=u.user_id AND o.order_status IN ('PAID','COMPLETED')
                    LEFT JOIN order_items oi ON oi.order_id=o.order_id
                    GROUP BY u.user_group
                    ORDER BY total_spending DESC
                """)

                credit = query_all(cur, """
                    SELECT u.username AS seller_name,u.user_group,u.credit_score,
                           CASE WHEN u.credit_score>=90 THEN 'Excellent'
                                WHEN u.credit_score>=80 THEN 'Good'
                                WHEN u.credit_score>=60 THEN 'Average' ELSE 'Poor' END AS credit_level,
                           COUNT(c.comment_id) AS review_count,
                           ROUND(AVG(c.seller_rating),2) AS average_seller_rating
                    FROM users u JOIN comments c ON c.seller_id=u.user_id
                    WHERE c.seller_rating IS NOT NULL
                    GROUP BY u.user_id,u.username,u.user_group,u.credit_score
                    ORDER BY average_seller_rating DESC,review_count DESC
                    LIMIT 12
                """)

                low_exposure = query_all(cur, """
                    WITH event_stats AS (
                        SELECT listing_id,SUM(event_type='IMPRESSION') AS impressions,
                               SUM(event_type='VIEW') AS views,SUM(event_type='CLICK') AS clicks
                        FROM listing_events GROUP BY listing_id
                    ), sales_stats AS (
                        SELECT oi.listing_id,COUNT(DISTINCT o.order_id) AS paid_order_count,
                               SUM(oi.quantity) AS sold_units,SUM(oi.line_total) AS gross_sales
                        FROM order_items oi JOIN orders o ON o.order_id=oi.order_id
                        WHERE o.order_status IN ('PAID','COMPLETED') GROUP BY oi.listing_id
                    ), active_base AS (
                        SELECT l.listing_id,l.title,c.category_name,l.seller_id,l.price,
                               COALESCE(e.impressions,0) AS impressions,COALESCE(e.views,0) AS views,
                               COALESCE(e.clicks,0) AS clicks,COALESCE(s.paid_order_count,0) AS paid_order_count,
                               COALESCE(s.sold_units,0) AS sold_units,COALESCE(s.gross_sales,0) AS gross_sales,
                               AVG(l.price) OVER (PARTITION BY l.category_id) AS category_average_price,
                               AVG(COALESCE(e.impressions,0)) OVER (PARTITION BY l.category_id) AS category_average_impressions
                        FROM listings l JOIN categories c ON c.category_id=l.category_id
                        LEFT JOIN event_stats e ON e.listing_id=l.listing_id
                        LEFT JOIN sales_stats s ON s.listing_id=l.listing_id
                        WHERE l.listing_status='ACTIVE'
                    )
                    SELECT listing_id,title,category_name,seller_id,price,
                           ROUND(category_average_price,2) AS category_average_price,
                           ROUND(price/NULLIF(category_average_price,0),2) AS price_index,
                           impressions,ROUND(category_average_impressions,1) AS category_average_impressions,
                           views,clicks,paid_order_count,sold_units,ROUND(gross_sales,2) AS gross_sales
                    FROM active_base
                    WHERE price/NULLIF(category_average_price,0)<0.80
                      AND impressions<category_average_impressions AND paid_order_count>0
                    ORDER BY paid_order_count DESC,impressions ASC
                    LIMIT 20
                """)

                monthly_revenue = query_all(cur, """
                    SELECT DATE_FORMAT(recorded_at,'%%Y-%%m') AS revenue_month,
                           COUNT(*) AS revenue_item_count,
                           ROUND(SUM(gross_amount),2) AS gross_transaction_amount,
                           ROUND(SUM(commission_amount),2) AS platform_revenue
                    FROM revenue_records GROUP BY DATE_FORMAT(recorded_at,'%%Y-%%m')
                    ORDER BY revenue_month
                """)

                category_revenue = query_all(cur, """
                    SELECT c.category_name,COUNT(rr.revenue_id) AS charged_order_item_count,
                           ROUND(SUM(rr.gross_amount),2) AS gross_transaction_amount,
                           ROUND(SUM(rr.commission_amount),2) AS platform_revenue
                    FROM revenue_records rr JOIN order_items oi ON oi.item_id=rr.order_item_id
                    JOIN listings l ON l.listing_id=oi.listing_id
                    JOIN categories c ON c.category_id=l.category_id
                    GROUP BY c.category_id,c.category_name
                    ORDER BY platform_revenue DESC
                """)

                funnel = query_one(cur, """
                    SELECT
                        SUM(event_type='IMPRESSION') AS impressions,
                        SUM(event_type='VIEW') AS views,
                        SUM(event_type='CLICK') AS clicks,
                        (SELECT COUNT(*) FROM orders WHERE order_status IN ('PAID','COMPLETED')) AS successful_orders,
                        (SELECT COALESCE(SUM(quantity),0) FROM order_items oi JOIN orders o ON o.order_id=oi.order_id
                         WHERE o.order_status IN ('PAID','COMPLETED')) AS sold_units
                    FROM listing_events
                """)

                return JSONResponse(json_safe({
                    "generated_at": datetime.utcnow().isoformat(timespec="seconds") + "Z",
                    "summary": summary,
                    "buyers": buyers,
                    "sellers": sellers,
                    "categories": categories,
                    "price_distribution": price_distribution,
                    "user_groups": user_groups,
                    "credit": credit,
                    "low_exposure": low_exposure,
                    "monthly_revenue": monthly_revenue,
                    "category_revenue": category_revenue,
                    "funnel": funnel,
                }))
        finally:
            connection.close()
    except Exception as exc:
        # Do not send connection credentials to clients; logs retain error details in host console.
        print(f"Dashboard query failed: {type(exc).__name__}: {exc}")
        raise HTTPException(status_code=503, detail="Dashboard data is temporarily unavailable. Check API logs and database connection settings.")


@app.get("/")
def root():
    return {"service": APP_NAME, "docs": "/docs", "health": "/api/health", "dashboard": "/api/dashboard"}
