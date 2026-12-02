# CampusTradeDB 校园二手交易平台数据库与数据分析仪表盘

CampusTradeDB 是一个基于 **MySQL 8** 的校园二手交易平台关系数据库课程项目。项目围绕用户、商品、订单、评价、平台佣金和商品曝光行为建立关系模型，并通过存储过程、触发器、视图和分析 SQL 实现交易规则维护及经营数据分析。

项目同时提供一个只读数据分析仪表盘：前端使用 HTML、CSS 和 JavaScript，部署在 GitHub Pages；后端使用 FastAPI，通过 PyMySQL 查询 MySQL 数据库，可部署在 Railway 等支持 Python 服务的平台。

> **项目范围说明：** 本项目侧重关系数据库设计、业务规则实现和统计分析，不是完整的线上交易系统。它不包含真实支付网关、退款、物流、即时通讯或生产级用户认证功能。

---

## 目录

- [一、项目功能](#一项目功能)
- [二、系统架构](#二系统架构)
- [三、项目目录](#三项目目录)
- [四、数据库设计](#四数据库设计)
- [五、环境要求](#五环境要求)
- [六、数据库初始化与 SQL 使用](#六数据库初始化与-sql-使用)
- [七、后端使用说明](#七后端使用说明)
- [八、前端使用说明](#八前端使用说明)
- [九、线上部署说明](#九线上部署说明)
- [十、常见问题排查](#十常见问题排查)
- [十一、安全与数据说明](#十一安全与数据说明)

---

## 一、项目功能

### 1. 数据库业务功能

- 用户与校园身份信息管理。
- 商品分类、商品发布和库存管理。
- 支持一个订单包含多个商品明细。
- 订单状态流转：`PENDING → PAID → COMPLETED`；待支付订单也可以转为 `CANCELLED`。
- 下单时预留库存，取消待支付订单时恢复库存。
- 支付成功后按订单商品明细生成平台佣金记录。
- 商品评价、卖家信用分和商品平均评分维护。
- 商品曝光、浏览和点击事件记录。

### 2. 数据分析仪表盘

前端访问后端 API，展示数据库中的统计结果，页面每 **60 秒**自动刷新一次，也支持手动刷新。

| 模块 | 主要内容 |
|---|---|
| 数据概览 | 活跃用户、商品数量、订单量、成交金额、平台佣金收入、曝光量等 KPI |
| 市场分析 | 商品分类表现、分类价格区间分布、商品价格统计 |
| 用户分析 | 活跃买家、活跃卖家、不同用户群体的交易行为 |
| 信用与评价 | 卖家评分、信用分和信用等级 |
| 收入分析 | 月度平台收入、分类平台收入 |
| 商品推广机会 | 筛选价格具有竞争力但曝光较低、且已有成交记录的商品 |
| 数据库设计 | EER 图、关系表结构、关系基数和规范化说明 |
| 业务逻辑与测试 | 函数、触发器、存储过程及数据完整性验证说明 |

商品推广模块采用价格与曝光数据的筛选规则，用于生成待关注商品列表；该结果属于分析线索，不代表低曝光必然导致或能够通过推广改善销量。

---

## 二、系统架构

```text
                         用户浏览器
                              |
                              v
               GitHub Pages（静态前端）
                 HTML / CSS / JavaScript
                              |
                  HTTPS 请求 /api/dashboard
                              |
                              v
                  Railway（FastAPI 后端）
                     Python / PyMySQL
                              |
                   Railway 私有网络连接
                              |
                              v
                     Railway MySQL 8
                       CampusTradeDB
```

各组件职责：

- **GitHub Pages：** 托管 `dashboard/frontend/` 下的静态文件，不运行 Python，也不直接连接 MySQL。
- **Railway Backend：** 运行 FastAPI，接收前端请求并从 MySQL 查询统计数据。
- **Railway MySQL：** 保存项目数据库。线上 Backend 通过 Railway 私有网络访问数据库。

前端不会直接访问 MySQL，也不应在前端代码中保存数据库用户名或密码。

---

## 三、项目目录

```text
CampusTradeDB/
├── README.md
├── CampusTradeDB_build_all.sql       # 数据库完整初始化脚本（包含 01～04）
├── sql/
│   ├── 01_schema.sql                 # 数据库、数据表、约束和索引
│   ├── 02_functions_triggers_procedures.sql  # 函数、触发器、存储过程
│   ├── 03_seed_data.sql              # 脱敏及模拟样例数据
│   ├── 04_views.sql                  # 分析视图
│   ├── 05_analysis_queries.sql       # 九组数据分析 SQL
│   ├── 06_validation.sql             # 数据完整性验证
│   ├── 07_demo_workflow.sql          # 端到端交易演示（会修改数据）
│   └── 08_repair_inventory.sql       # 初始数据导入后的库存校正
├── dashboard/
│   ├── frontend/
│   │   ├── index.html                # 仪表盘页面结构
│   │   ├── styles.css                # 页面样式
│   │   ├── app.js                    # API 请求、数据渲染和图表
│   │   ├── config.js                 # API 地址和自动刷新间隔
│   │   └── assets/                   # EER 图等静态资源
│   ├── backend/
│   │   ├── main.py                   # FastAPI 应用和数据查询
│   │   ├── requirements.txt         # Python 依赖
│   │   └── .env.example              # 本地环境变量模板
│   ├── sql/
│   │   └── create_readonly_user.sql  # 创建只读数据库账户的可选脚本
│   ├── README.md                     # 仪表盘补充说明
│   ├── DEPLOYMENT_CHECKLIST.md       # 部署检查清单
│   └── UPDATE_NOTES.md               # 仪表盘版本更新记录
├── diagrams/
│   ├── CampusTradeDB_ERD.png
│   ├── CampusTradeDB_ERD.svg
│   └── campustradedb_erd.mmd
├── docs/
│   ├── project_design_report.md      # 项目设计报告
│   ├── relational_schema.md          # 关系模式和规范化说明
│   ├── data_migration_notes.md       # 数据迁移规则及说明
│   └── test_plan.md                  # 测试计划
└── data/
    ├── migration_manifest.json
    └── *_migration_audit.csv         # 数据迁移审计文件
```

---

## 四、数据库设计

### 1. 核心数据表

数据库包含 8 张核心表：

| 数据表 | 主键 | 主要用途 |
|---|---|---|
| `users` | `user_id` | 用户资料、用户群体、账户状态、卖家信用分 |
| `categories` | `category_id` | 商品分类 |
| `listings` | `listing_id` | 商品信息、卖家、价格、初始库存和可用库存 |
| `orders` | `order_id` | 订单头信息、买家、订单状态和订单总额 |
| `order_items` | `item_id` | 订单商品明细、购买数量和下单时的价格快照 |
| `comments` | `comment_id` | 商品评价、卖家评价及可选的订单关联 |
| `revenue_records` | `revenue_id` | 按已支付订单商品明细记录的平台佣金 |
| `listing_events` | `event_id` | 商品曝光、浏览和点击事件 |

### 2. 主要表关系

- 一个用户可以发布多个商品；每个商品对应一个卖家。
- 一个分类可以包含多个商品；每个商品属于一个分类。
- 一个用户可以创建多个订单；每个订单对应一个买家。
- 一个订单可以包含多个 `order_items`；每条订单明细对应一个商品。
- 一个商品可以出现在多条订单明细中。
- 用户可以发布多条评价；商品也可以关联多条评价和曝光事件。
- 一条已支付订单商品明细最多对应一条佣金记录。
- 商品曝光事件可以关联用户，也允许匿名事件。

订单与商品之间的多对多关系通过 `order_items` 拆分，订单明细保存购买时的单价，避免商品后续改价影响历史订单金额。

### 3. 规范化与完整性

- **1NF：** 字段保持原子性；订单中的多个商品通过多条订单明细保存，不将重复商品信息塞入单个字段。
- **2NF：** 表使用单列主键，非主属性依赖于完整主键；订单与商品的多对多关系由中间表处理。
- **3NF：** 商品分类独立存放在 `categories`，用户和商品通过外键关联；信用等级可由信用分计算，不重复存储。

数据库结合主键、外键、唯一约束、CHECK 约束、索引、存储过程和触发器维护业务规则。部分统计字段（例如订单总额、卖家信用分、商品平均评分和库存）作为受控缓存，由业务逻辑对象维护，并由验证脚本检查一致性。

EER 图：`diagrams/CampusTradeDB_ERD.png`；可编辑源文件：`diagrams/campustradedb_erd.mmd`。

---

## 五、环境要求

### 数据库

- MySQL **8.0.30 或更高版本**。
- 推荐使用 MySQL Workbench 8.x 执行 SQL。
- 字符集为 `utf8mb4`，使用 `utf8mb4_0900_ai_ci` 排序规则。
- 项目使用 MySQL 8 的 CHECK 约束、CTE 等功能，不建议使用旧版 MySQL 或 MariaDB 直接替代。

### 后端

- Python 3。
- FastAPI、Uvicorn、PyMySQL。
- MySQL 使用 `caching_sha2_password` 或 `sha256_password` 认证时，需要 PyMySQL 的 RSA 扩展依赖，即 `PyMySQL[rsa]`（会安装 `cryptography`）。

建议 `dashboard/backend/requirements.txt` 至少包含：

```text
fastapi==0.115.12
uvicorn[standard]==0.34.0
PyMySQL[rsa]==1.1.1
```

---

## 六、数据库初始化与 SQL 使用

### 1. 推荐：执行完整初始化脚本

首次创建数据库时，推荐使用根目录的 `CampusTradeDB_build_all.sql`。该文件按顺序整合了：

1. `sql/01_schema.sql`
2. `sql/02_functions_triggers_procedures.sql`
3. `sql/03_seed_data.sql`
4. `sql/04_views.sql`

在 MySQL Workbench 中：

1. 连接目标 MySQL 8 实例。
2. 打开 `CampusTradeDB_build_all.sql`。
3. 执行整个脚本。
4. 刷新 Schemas，确认出现 `CampusTradeDB`。
5. 继续执行库存校正、数据验证和分析查询（见下文）。

**重要：完整初始化脚本不是增量更新脚本。** 它包含删除并重建项目表的操作，会重置 `CampusTradeDB` 中的项目表和样例数据。不要在已有真实业务数据的数据库上随意重新执行。

### 2. 初始化后建议执行的脚本

首次导入样例数据后，建议按顺序执行：

```text
sql/08_repair_inventory.sql
sql/06_validation.sql
sql/05_analysis_queries.sql
```

说明：

- `08_repair_inventory.sql`：根据初始库存和未取消订单的预留数量重新计算可用库存。该脚本用于修正初次导入样例数据时可能出现的库存重复扣减；可重复执行，但应按项目初始化流程使用，不要把它当作日常线上库存维护脚本。
- `06_validation.sql`：检查订单金额、订单明细、库存、佣金、卖家信用分、商品评分和外键引用等数据一致性。正常情况下应得到 `PASS`，且问题计数为 0。脚本会临时创建并在执行后删除验证存储过程，不会修改业务表数据。
- `05_analysis_queries.sql`：执行九组独立的数据分析查询，查看买家、卖家、分类、用户群体、评价、推广机会、平台收入和转化漏斗等结果。

### 3. 分文件初始化方式

如需逐个理解或调试 SQL，可以按以下顺序执行：

```text
sql/01_schema.sql
sql/02_functions_triggers_procedures.sql
sql/03_seed_data.sql
sql/04_views.sql
sql/08_repair_inventory.sql
sql/06_validation.sql
```

`sql/05_analysis_queries.sql` 是查询分析脚本，可在初始化和验证之后执行。`sql/07_demo_workflow.sql` 是可选的状态变更演示，单独执行，详见下文。

### 4. 命令行初始化示例（macOS / Linux）

在项目根目录执行：

```bash
mysql -u root -p < CampusTradeDB_build_all.sql
mysql -u root -p CampusTradeDB < sql/08_repair_inventory.sql
mysql -u root -p CampusTradeDB < sql/06_validation.sql
mysql -u root -p CampusTradeDB < sql/05_analysis_queries.sql
```

执行时根据目标数据库账号调整 `-u` 后的用户名。

### 5. 每个 SQL 文件的作用

| 文件 | 作用 | 是否会改变业务数据 |
|---|---|---|
| `CampusTradeDB_build_all.sql` | 完整构建脚本，整合建表、业务对象、样例数据和视图 | **会**；会删除并重建项目表、重新写入样例数据 |
| `sql/01_schema.sql` | 创建数据库和 8 张核心表，定义主键、外键、索引、唯一约束及 CHECK 约束 | **会**；会删除并重建现有项目表 |
| `sql/02_functions_triggers_procedures.sql` | 创建 2 个函数、8 个触发器和 10 个存储过程 | 创建或替换数据库对象；通常不直接重置样例业务数据 |
| `sql/03_seed_data.sql` | 插入用户、分类、商品、订单、订单明细、评价及曝光事件等样例数据 | **会**；会插入样例数据 |
| `sql/04_views.sql` | 创建 3 个分析视图 | 创建或替换视图 |
| `sql/05_analysis_queries.sql` | 9 组业务分析 SQL | 只查询数据 |
| `sql/06_validation.sql` | 检查数据完整性和业务字段一致性 | 不修改业务表数据；临时创建并删除验证存储过程 |
| `sql/07_demo_workflow.sql` | 演示创建多商品订单、支付、完成订单和提交评价 | **会**；会新增订单、订单明细、佣金记录和评价，并影响库存及评分 |
| `sql/08_repair_inventory.sql` | 根据订单预留情况重新计算商品可用库存 | **会**；会更新 `listings.available_quantity` |
| `dashboard/sql/create_readonly_user.sql` | 创建仅有 `SELECT` 权限的 `campus_dashboard` 数据库用户 | **会**；会创建数据库账户并授予权限 |

### 6. 函数、触发器和存储过程说明

#### 函数（2 个）

| 函数 | 作用 |
|---|---|
| `fn_calculate_commission(amount, rate)` | 根据订单商品金额和佣金比例计算平台佣金，保留两位小数 |
| `fn_get_credit_level(score)` | 将卖家信用分映射为 `EXCELLENT`、`GOOD`、`FAIR` 或 `NEEDS_IMPROVEMENT` |

#### 触发器（8 个）

| 触发器 | 作用 |
|---|---|
| `trg_order_items_bi_stock` | 新增订单明细前检查商品状态、买卖双方关系和可用库存，并预留库存 |
| `trg_orders_bu_validate` | 限制订单状态流转，并维护支付时间、完成时间 |
| `trg_orders_au_revenue_and_stock` | 订单首次支付时按订单明细生成佣金记录；待支付订单取消时恢复库存 |
| `trg_comments_bi_validate` | 新增评价前检查评价人、商品、卖家及可选订单关联是否合法 |
| `trg_comments_ai_refresh_ratings` | 新增评价后更新卖家信用分和商品平均评分 |
| `trg_comments_bu_validate` | 修改评价前检查评价关系是否合法 |
| `trg_comments_au_refresh_ratings` | 修改评价后重新计算受影响卖家和商品的评分 |
| `trg_comments_ad_refresh_ratings` | 删除评价后重新计算卖家信用分和商品平均评分 |

#### 存储过程（10 个）

| 存储过程 | 作用 |
|---|---|
| `sp_refresh_seller_credit` | 根据卖家评价重新计算卖家信用分 |
| `sp_refresh_listing_rating` | 根据商品评价重新计算商品平均评分 |
| `sp_refresh_all_scores` | 批量刷新所有卖家信用分和商品评分 |
| `sp_place_order` | 创建待支付订单及第一条订单明细 |
| `sp_add_order_item` | 向待支付订单增加商品明细，并更新订单总额 |
| `sp_pay_order` | 将待支付订单变更为已支付，触发佣金生成 |
| `sp_complete_order` | 将已支付订单变更为已完成 |
| `sp_cancel_order` | 取消待支付订单并恢复预留库存 |
| `sp_add_review` | 提交与符合条件的交易关联的评价 |
| `sp_remove_listing` | 删除商品相关评价和曝光事件；有订单历史的商品执行软删除，无历史订单的商品可删除记录 |

### 7. 视图说明（3 个）

| 视图 | 作用 |
|---|---|
| `vw_listing_performance` | 汇总商品曝光、浏览、点击、成交和转化率 |
| `vw_seller_performance` | 汇总卖家信用等级、商品数量、订单量、销量和成交额 |
| `vw_monthly_platform_revenue` | 按月份汇总佣金记录数、交易金额和平台收入 |

### 8. 九组分析查询说明

`sql/05_analysis_queries.sql` 包含以下分析主题：

1. **活跃买家：** 按成功订单数、购买件数和支出分析买家。
2. **活跃卖家：** 按商品数量、成功订单、销量和销售额分析卖家。
3. **分类热度与价格分布：** 比较分类销量、活跃商品及商品价格区间。
4. **不同用户群体的交易行为：** 对比本科生、研究生、教师、职员等群体的交易和消费。
5. **评价与卖家信用：** 对比卖家评价和系统信用分。
6. **低曝光推广候选：** 筛选价格相对有竞争力、曝光低于同类参考且存在成功交易的商品。
7. **月度平台收入：** 按月份统计平台佣金收入。
8. **分类平台收入：** 分析不同商品分类带来的平台佣金。
9. **转化漏斗：** 统计曝光、浏览、点击及成功订单等指标。

低曝光推广查询使用同分类商品平均价格作为参考，并要求候选商品至少有一笔已支付或已完成订单。结果仅用于筛选分析，不应解释为因果结论。

### 9. 可选：运行交易演示

`sql/07_demo_workflow.sql` 演示一笔两件商品的交易流程：创建订单、添加第二件商品、支付、完成订单、提交评价，并查询佣金记录。

```sql
-- 在 MySQL Workbench 中打开并执行：
-- sql/07_demo_workflow.sql
```

**该脚本会修改数据库状态。** 请只在演示库或可随时重建的测试数据库执行，不要在需要保留的线上业务数据上运行。执行后若要恢复原始样例数据，需要重新执行完整初始化流程。

### 10. 样例数据规模

初始样例数据规模如下：

| 数据表 | 记录数 |
|---|---:|
| `users` | 48 |
| `categories` | 8 |
| `listings` | 78 |
| `orders` | 354 |
| `order_items` | 366 |
| `comments` | 50 |
| `revenue_records` | 195 |
| `listing_events` | 8,405 |

样例数据由原课程项目数据清洗、匿名化和扩展而来。用户群体、校园区域、商品分类、部分商品标题和价格映射、六笔多商品订单及商品曝光事件包含模拟生成内容，并非原始系统的真实记录。迁移规则和审计信息见 `docs/data_migration_notes.md` 与 `data/` 目录。

---

## 七、后端使用说明

后端代码位于 `dashboard/backend/`，主要文件为：

- `main.py`：创建 FastAPI 应用、读取环境变量、连接 MySQL，并执行仪表盘查询。
- `requirements.txt`：Python 依赖。
- `.env.example`：本地运行时的环境变量模板。

后端目前提供以下接口：

| 请求方式 | 路径 | 说明 |
|---|---|---|
| `GET` | `/` | 返回服务名称和接口路径 |
| `GET` | `/api/health` | 检查数据库连接，返回数据库名称和 MySQL 版本 |
| `GET` | `/api/dashboard` | 返回仪表盘全部统计模块所需的 JSON 数据 |
| `GET` | `/docs` | FastAPI 自动生成的 Swagger 接口文档 |

`/api/dashboard` 返回的主要字段包括：`generated_at`、`summary`、`buyers`、`sellers`、`categories`、`price_distribution`、`user_groups`、`credit`、`low_exposure`、`monthly_revenue`、`category_revenue` 和 `funnel`。

### 1. 配置本地数据库连接

先进入后端目录：

```bash
cd CampusTradeDB/dashboard/backend
```

复制环境变量模板：

```bash
cp .env.example .env
```

打开 `.env`，根据本机 MySQL 实际连接信息填写：

```dotenv
MYSQL_HOST=127.0.0.1
MYSQL_PORT=3306
MYSQL_USER=campus_dashboard
MYSQL_PASSWORD=替换为本地数据库用户密码
MYSQL_DATABASE=CampusTradeDB
MYSQL_SSL=false
CORS_ORIGINS=http://127.0.0.1:5500,http://localhost:5500
```

如果使用本地管理员账户进行课程演示，`MYSQL_USER` 和 `MYSQL_PASSWORD` 填写对应账户信息即可；但长期运行或公开部署应优先使用专门创建的只读账户，而不是 MySQL `root`。

### 2. 安装依赖

建议在已有 Conda 环境或 Python 虚拟环境中操作：

```bash
python -m pip install -r requirements.txt
```

确保 `requirements.txt` 中包含 `PyMySQL[rsa]`。如果 MySQL 使用 `caching_sha2_password` 或 `sha256_password` 认证，该扩展会安装 `cryptography`，否则可能出现：

```text
RuntimeError: 'cryptography' package is required for sha256_password or caching_sha2_password auth methods
```

### 3. 启动 FastAPI

macOS / Linux 可在后端目录执行：

```bash
set -a
source .env
set +a

python -m uvicorn main:app --reload --host 127.0.0.1 --port 8000
```

服务启动后可访问：

```text
http://127.0.0.1:8000/
http://127.0.0.1:8000/api/health
http://127.0.0.1:8000/api/dashboard
http://127.0.0.1:8000/docs
```

建议先确认 `/api/health` 返回 `status: ok`，再检查 `/api/dashboard` 是否返回完整 JSON。

### 4. 后端连接和权限说明

后端通过以下环境变量连接数据库：

| 变量 | 用途 | 示例 |
|---|---|---|
| `MYSQL_HOST` | MySQL 主机名 | `127.0.0.1` 或 Railway 私有域名 |
| `MYSQL_PORT` | MySQL 端口 | `3306` 或服务提供的端口 |
| `MYSQL_USER` | 数据库用户名 | `campus_dashboard` |
| `MYSQL_PASSWORD` | 数据库密码 | 本地或云端数据库密码 |
| `MYSQL_DATABASE` | 数据库名称 | `CampusTradeDB` |
| `MYSQL_SSL` | 是否启用 TLS/SSL | `false` 或 `true` |
| `CORS_ORIGINS` | 允许跨域访问的前端 Origin，多个地址用逗号分隔 | `https://OWNER.github.io` |

当前 API 的查询逻辑执行的是统计查询，不提供新增订单或修改商品的业务接口。不过，如果配置的是 `root` 账户，数据库连接本身仍然拥有较高权限；“代码只执行 SELECT”不等于“数据库账户被限制为只读”。建议使用 `dashboard/sql/create_readonly_user.sql` 创建专用只读账户。

---

## 八、前端使用说明

前端文件位于 `dashboard/frontend/`：

- `index.html`：页面结构和图表容器。
- `styles.css`：页面样式和布局。
- `app.js`：向后端请求数据，填充统计卡片、表格和图表。
- `config.js`：配置后端 API 地址和自动刷新间隔。

### 1. 配置 API 地址

打开 `dashboard/frontend/config.js`：

```javascript
// 本地开发时：
window.CAMPUS_TRADE_API_BASE = "http://127.0.0.1:8000";
window.CAMPUS_TRADE_REFRESH_MS = 60000;
```

本地开发时保持上述配置即可。线上部署时，将 API 地址替换为 Railway 为 Backend 生成的公网 HTTPS 域名，例如：

```javascript
window.CAMPUS_TRADE_API_BASE = "https://你的-backend.up.railway.app";
window.CAMPUS_TRADE_REFRESH_MS = 60000;
```

注意：

- 使用 **Backend 的公网 HTTPS 域名**，不要使用 MySQL 域名或 `*.railway.internal` 私有域名。
- API 地址末尾不要添加 `/`。
- 不要把数据库账号、数据库密码写进前端文件。

### 2. 本地启动静态前端

保持后端服务运行，另开一个终端窗口：

```bash
cd CampusTradeDB/dashboard/frontend
python -m http.server 5500 --bind 127.0.0.1
```

浏览器打开：

```text
http://127.0.0.1:5500
```

请通过本地 HTTP 服务访问前端，不要直接双击 `index.html` 使用 `file://` 协议。

### 3. 自动刷新

`CAMPUS_TRADE_REFRESH_MS` 的单位是毫秒，默认值 `60000` 表示每 60 秒请求一次 `/api/dashboard`。修改配置后刷新页面即可生效。

---

## 九、线上部署说明

当前建议的部署方式：**GitHub Pages 托管前端，Railway 托管 FastAPI 和 MySQL。**

### 1. Railway 部署 MySQL

1. 在 Railway 创建一个 Project。
2. 在该 Project 中添加 MySQL 数据库服务。
3. 初次导入数据库时，可临时启用 MySQL 的 Public Networking / TCP Proxy，让本机 MySQL Workbench 连接云端数据库。
4. 使用 MySQL Workbench 连接 Railway 提供的公网代理主机和端口，导入 `CampusTradeDB_build_all.sql`。
5. 依次执行 `sql/08_repair_inventory.sql` 和 `sql/06_validation.sql`，确认验证通过。
6. 数据导入完成后，如不再需要外部连接，可关闭 MySQL 公网访问；Backend 后续通过 Railway 私有网络访问 MySQL。

**不要把本机 `127.0.0.1` 配置为云端 Backend 的数据库地址。** 本地 MySQL 不会自动同步到 Railway，云端数据库需要单独初始化和导入数据。

### 2. Railway 部署 FastAPI Backend

在与 MySQL **同一个 Railway Project、同一个 Environment** 中添加 GitHub Repo 服务，并选择项目仓库。

Backend 服务配置：

| 设置项 | 配置 |
|---|---|
| Root Directory | `/dashboard/backend` |
| Build Command | `pip install -r requirements.txt` |
| Start Command | `uvicorn main:app --host 0.0.0.0 --port $PORT` |

在 Backend 的 Variables 中配置环境变量。假设 Railway 中数据库服务名称为 `MySQL`，可以使用 Reference Variables：

```text
MYSQL_HOST=${{MySQL.MYSQLHOST}}
MYSQL_PORT=${{MySQL.MYSQLPORT}}
MYSQL_USER=${{MySQL.MYSQLUSER}}
MYSQL_PASSWORD=${{MySQL.MYSQLPASSWORD}}
MYSQL_DATABASE=CampusTradeDB
MYSQL_SSL=false
CORS_ORIGINS=https://你的GitHub用户名.github.io
```

说明：

- `MySQL` 必须替换为 Railway 画布中实际的数据库服务名称，大小写及名称需匹配。
- `MYSQLHOST`、`MYSQLPORT`、`MYSQLUSER`、`MYSQLPASSWORD` 是 Railway MySQL 服务提供的变量；上面的写法通过服务引用传递给 Backend。
- 上述用户和密码配置使用 Railway MySQL 服务自动生成的默认账号。为提高安全性，建议执行 `dashboard/sql/create_readonly_user.sql` 创建 `campus_dashboard` 只读账户，然后将 `MYSQL_USER` 和 `MYSQL_PASSWORD` 改成该只读账户的用户名与密码。
- `MYSQL_DATABASE` 应与实际导入的数据库名称一致，即 `CampusTradeDB`。
- `CORS_ORIGINS` 只填写网站 Origin，不要带 GitHub 仓库路径，也不要在末尾添加 `/`。例如 GitHub Pages 地址是 `https://owner.github.io/repository/` 时，Origin 是 `https://owner.github.io`。
- MySQL 和 Backend 应位于同一个 Railway Project 和 Environment，才能通过 Railway 私有网络域名互通。

保存变量并部署后，进入 Backend 的 Public Networking 设置，为 API 生成公网 HTTPS 域名。验证：

```text
https://你的Backend域名/api/health
https://你的Backend域名/api/dashboard
https://你的Backend域名/docs
```

其中 `/api/health` 返回 `status: ok` 说明数据库连接正常；`/api/dashboard` 应返回完整统计 JSON。

### 3. GitHub Pages 部署前端

1. 将项目推送到 GitHub 仓库的 `main` 分支。
2. 打开仓库 `Settings → Pages`。
3. 将 Build and deployment 的 Source 设置为 **GitHub Actions**。
4. 修改 `dashboard/frontend/config.js`，把 `CAMPUS_TRADE_API_BASE` 设置为 Railway Backend 的公网 HTTPS 域名。
5. 提交并推送前端变更。
6. 打开仓库 `Actions`，等待 `Deploy CampusTradeDB dashboard to GitHub Pages` 工作流成功。
7. 访问 GitHub Pages 页面，强制刷新并检查仪表盘数据。

仓库内的 `.github/workflows/pages.yml` 会将 `dashboard/frontend/` 发布到 GitHub Pages。工作流监听 `dashboard/frontend/**` 和工作流文件的变更；仅修改根目录 README 通常不会触发前端重新部署。

### 4. 上线后的跨域配置

Railway Backend 的 `CORS_ORIGINS` 必须与浏览器地址栏中的前端 Origin 完全一致。例如：

```text
CORS_ORIGINS=https://cosychen666.github.io
```

不要填写：

```text
https://cosychen666.github.io/CampusTradeDB/
```

CORS 只决定浏览器是否允许前端读取后端响应，不等同于 API 身份认证或数据库权限控制。

---

## 十、常见问题排查

| 现象 / 错误 | 常见原因 | 排查方向 |
|---|---|---|
| `Name or service not known`，无法解析 `mysql.railway.internal` | Backend 和 MySQL 不在同一个 Project / Environment，或 Host 引用配置错误 | 检查两个服务是否位于同一 Project、同一 Environment；检查 `MYSQL_HOST` 引用的服务名称和变量 |
| `Access denied for user` | 用户名、密码错误或账号没有访问权限 | 检查 `MYSQL_USER`、`MYSQL_PASSWORD`，确认该账号有 `CampusTradeDB` 的权限 |
| `cryptography package is required` | PyMySQL 使用 MySQL SHA-2 认证，但缺少 RSA 加密依赖 | 在 `requirements.txt` 使用 `PyMySQL[rsa]==1.1.1`，重新部署 Backend |
| `/api/health` 返回 `Database unavailable` | 数据库连接、认证或环境变量配置错误 | 查看 Railway Backend Logs 中的具体异常；确认 MySQL 服务在线 |
| `/api/health` 正常但 `/api/dashboard` 返回 503 | Dashboard 的某条统计 SQL 执行失败，或表/字段/视图不匹配 | 查看 Railway 日志中的 `Dashboard query failed`，根据具体 SQL 异常排查 |
| 前端提示 CORS policy | `CORS_ORIGINS` 与浏览器实际 Origin 不一致，或新变量尚未部署生效 | 检查 Origin 是否精确匹配；修改 Variables 后重新部署 Backend |
| 前端仍然请求 `127.0.0.1:8000` | GitHub Pages 仍加载旧版 `config.js` 或浏览器缓存 | 检查线上 `config.js` 内容、GitHub Actions 部署状态，并强制刷新页面 |
| 前端 `Failed to fetch` | API 地址不可达、HTTPS/HTTP 混用、CORS 或网络问题 | 浏览器开发者工具中检查 Network 请求 URL、状态码和响应头 |
| 数据库表不存在 | 初始化 SQL 未完整执行或导入到了其他数据库 | 检查当前数据库是否为 `CampusTradeDB`，执行 `SHOW TABLES;` |
| 库存验证不通过 | 初始样例订单明细触发库存预留后，库存值需要校正 | 在初始导入后执行 `sql/08_repair_inventory.sql`，再运行验证脚本 |

定位问题时，建议先直接访问 `/api/health` 和 `/api/dashboard`，再打开浏览器开发者工具的 `Network` 面板检查前端请求。后端返回的通用 503 详情不会展示真实 SQL 异常；应查看 Railway Backend 运行日志中的 `Dashboard query failed`。

---

## 十一、安全与数据说明

1. **不要提交真实密钥。** `dashboard/backend/.env` 仅用于本地开发，应由 `.gitignore` 排除；提交代码时只保留 `.env.example`。不要把数据库密码、连接串或真实凭据写进 README、前端文件或 Git 仓库。
2. **优先使用数据库只读账户。** `dashboard/sql/create_readonly_user.sql` 可由数据库管理员执行，用于创建 `campus_dashboard` 用户，并只授予 `CampusTradeDB.*` 的 `SELECT` 权限。若为了演示使用 Railway 自动生成的默认数据库账户，应认识到该账户通常拥有较高权限，不建议作为长期生产配置。
3. **减少数据库公网暴露。** 公网 TCP 代理只在本地导入数据库等必要操作期间开启；Backend 应通过同一 Railway Project 内的私有网络连接 MySQL。
4. **CORS 不是身份认证。** 允许某个网页来源访问 API，并不能阻止其他客户端直接请求公开 API。公开部署时不要暴露敏感数据；正式业务系统还应增加身份认证、授权和访问限制。
5. **样例数据不是生产数据。** 项目数据经过匿名化和模拟扩展，不应视为真实用户、交易或经营记录。
6. **重新初始化会重置数据。** `CampusTradeDB_build_all.sql` 和 `sql/01_schema.sql` 会删除并重建项目表；`sql/07_demo_workflow.sql` 会新增交易数据。执行前应备份并确认当前数据库用途。
7. **仪表盘是轮询更新。** 前端每 60 秒请求一次 API，不是 WebSocket 实时推送。数据库中的变化会在下一次请求或手动刷新后显示。

---

## 相关文档

- [关系模式与规范化说明](docs/relational_schema.md)
- [项目设计报告](docs/project_design_report.md)
- [数据迁移说明](docs/data_migration_notes.md)
- [测试计划](docs/test_plan.md)
- [EER 图](diagrams/CampusTradeDB_ERD.png)
- [仪表盘部署检查清单](dashboard/DEPLOYMENT_CHECKLIST.md)
