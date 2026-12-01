# CampusTradeDB — MySQL 8.0 Database Project

本项目基于你上传的 `CourseDesign-main.zip` 中 `software-db.sql` 的真实表结构和样例记录，重新整理并扩展为符合主题 **CampusTradeDB: A Relational Database for a Campus Second-Hand Trading Platform** 的关系数据库课程项目。

> 原始压缩包不会被覆盖。新数据库名为 `CampusTradeDB`，与旧数据库 `software-db` 分开。

## 1. 项目包含什么

- 8 张核心表：`users`、`categories`、`listings`、`orders`、`order_items`、`comments`、`revenue_records`、`listing_events`。
- EER 图（PNG / SVG / Mermaid 源文件）与关系模式说明。
- 经过清洗、匿名化和扩展的样例数据。
- 2 个 Functions、8 个 Triggers、10 个 Stored Procedures。
- 3 个分析视图和 9 组分析 SQL。
- 数据完整性验证脚本、业务规则测试计划和一个端到端交易演示脚本。
- 数据迁移审计 CSV，记录旧记录如何映射到新结构。

## 2. 环境要求

- MySQL 8.0.30 或更高版本。
- 推荐使用 MySQL Workbench 8.x。
- 数据库字符集：`utf8mb4`。

本项目使用 MySQL 8 的 `utf8mb4_0900_ai_ci` 排序规则和 CHECK 约束，不建议直接用旧版本 MySQL 或 MariaDB 执行。

## EER Diagram

![CampusTradeDB EER Diagram](diagrams/CampusTradeDB_ERD.png)

可编辑源文件：`diagrams/campustradedb_erd.mmd` 和 `diagrams/CampusTradeDB_ERD.svg`。

## 3. 最简单的安装方式

### 方式 A：执行一份总 SQL 文件

在 MySQL Workbench 中连接本机 MySQL：

1. 打开 `CampusTradeDB_build_all.sql`。
2. 使用 **Execute All** 执行整个脚本。
3. 执行结束后，在 Schemas 面板刷新，确认出现 `CampusTradeDB`。
4. 打开 `sql/06_validation.sql` 并执行，检查所有完整性问题是否为 0。
5. 打开 `sql/05_analysis_queries.sql`，逐条运行分析查询。

### 方式 B：分文件执行

按以下顺序执行：

1. `sql/01_schema.sql`
2. `sql/02_functions_triggers_procedures.sql`
3. `sql/03_seed_data.sql`
4. `sql/04_views.sql`
5. `sql/06_validation.sql`
6. `sql/05_analysis_queries.sql`

`sql/07_demo_workflow.sql` 是可选演示，会向数据库新增一笔订单、两条订单明细和一条评论，不要把它当成只读验证脚本。业务规则测试清单见 `docs/test_plan.md`。

### 命令行方式（macOS / Linux）

在解压后的项目目录中运行：

```bash
mysql -u root -p < CampusTradeDB_build_all.sql
```

然后执行验证脚本：

```bash
mysql -u root -p CampusTradeDB < sql/06_validation.sql
```

执行分析查询：

```bash
mysql -u root -p CampusTradeDB < sql/05_analysis_queries.sql
```

## 4. 重新初始化数据库

`sql/01_schema.sql` 会删除并重建 `CampusTradeDB` 中的项目表，然后重新执行总脚本即可恢复初始样例数据。

**注意：重新运行 `CampusTradeDB_build_all.sql` 会重置新数据库中的数据。不要把它当作增量更新脚本。它不会删除旧的 `software-db` 数据库。**

## 5. 数据说明

新数据由原项目中 48 个用户、78 个商品、348 个订单和 50 条评论迁移而来，并经过引用修复、匿名化和规范化；另增加 6 个多商品订单以及商品曝光/浏览/点击事件。

最终样例数据量：

| Table | Rows |
|---|---:|
| users | 48 |
| categories | 8 |
| listings | 78 |
| orders | 354 |
| order_items | 366 |
| comments | 50 |
| revenue_records | 195 |
| listing_events | 8,405 |

迁移规则和已知局限见 `docs/data_migration_notes.md`。特别注意：用户群体、商品分类、商品标题、分类化价格和曝光行为属于为课程分析生成的模拟数据，并非原项目真实记录。

## 6. Functions / Triggers / Stored Procedures

### Functions

- `fn_calculate_commission(amount, rate)`：计算平台佣金。
- `fn_get_credit_level(score)`：把信用分转为信用等级。

### Main triggers

- `trg_order_items_bi_stock`：检查商品状态、买卖双方关系和可售库存，并原子扣减库存。
- `trg_orders_bu_validate`：限制订单状态变化并设置支付/完成时间。
- `trg_orders_au_revenue_and_stock`：订单首次支付时为每条订单明细生成佣金记录；取消未支付订单时恢复库存。
- `trg_comments_*`：验证评论目标，并在新增、修改、删除评论后重新计算卖家信用分和商品评分。

### Main stored procedures

- `sp_place_order`：创建 PENDING 订单和第一条商品明细。
- `sp_add_order_item`：向 PENDING 订单添加另一件商品。
- `sp_pay_order`：支付订单，收入触发器随之执行。
- `sp_complete_order`：完成已支付订单。
- `sp_cancel_order`：取消未支付订单并恢复库存。
- `sp_add_review`：提交与已支付/完成订单关联的评价。
- `sp_remove_listing`：删除商品相关评论和曝光事件；有历史订单的商品保留记录并软删除。

## 7. 分析内容

`sql/05_analysis_queries.sql` 包含：

1. Most Active Buyers
2. Most Active Sellers
3. Category Popularity and Price Distribution
4. Trading Behaviour Across User Groups
5. Comments and Seller Credit
6. Attractive-Price Listings with Low Exposure
7. Platform Revenue by Month
8. Platform Revenue by Category
9. Impression-to-View and View-to-Click Funnel

低曝光推广查询采用同类商品平均挂牌价作为价格基准，并要求商品至少有一笔已支付/完成订单。结果是推广候选列表，不应解释为因果结论。

## 8. 文件结构

```text
CampusTradeDB/
├── CampusTradeDB_build_all.sql
├── README.md
├── sql/
│   ├── 01_schema.sql
│   ├── 02_functions_triggers_procedures.sql
│   ├── 03_seed_data.sql
│   ├── 04_views.sql
│   ├── 05_analysis_queries.sql
│   ├── 06_validation.sql
│   └── 07_demo_workflow.sql
├── diagrams/
│   ├── CampusTradeDB_ERD.png
│   ├── CampusTradeDB_ERD.svg
│   └── campustradedb_erd.mmd
├── docs/
│   ├── data_migration_notes.md
│   ├── relational_schema.md
│   ├── project_design_report.md
│   └── test_plan.md
└── data/
    ├── legacy_listing_migration_audit.csv
    ├── legacy_order_migration_audit.csv
    ├── legacy_comment_migration_audit.csv
    └── migration_manifest.json
```

## 9. 重要限制

本包实现的是数据库课程项目，不是可直接部署的线上交易服务。它不包括真实支付网关、退款、纠纷处理、物流、消息系统或生产级身份认证。原压缩包中的旧密码、手机号、邮箱和 token 未迁移；演示用户名和 `.example` 邮箱只是匿名化测试数据。

## Analytics dashboard

A read-only web analytics dashboard has been added under `dashboard/`.

- Frontend: `dashboard/frontend/` (static HTML/CSS/JS; GitHub Pages compatible)
- Backend: `dashboard/backend/` (FastAPI + PyMySQL; read-only API)
- Dashboard SQL account: `dashboard/sql/create_readonly_user.sql`
- Live analytics: KPI summary, buyer/seller rankings, category performance, buyer-group comparison, seller credit, revenue, conversion funnel and low-exposure listings
- Expanded views: category price distribution, EER/database design and normalization, plus business logic and test-plan evidence
- Deployment guide: `dashboard/README.md`

The dashboard polls the API every 60 seconds. GitHub Pages hosts the static frontend; the FastAPI API and MySQL database must be hosted separately for public live data. See `dashboard/DEPLOYMENT_CHECKLIST.md` before deployment.
