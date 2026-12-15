# Mo6ki 本地数据库与 DBeaver

本地开发数据库使用 PostgreSQL 17。容器只监听 `127.0.0.1`，因此同一局域网中的其他设备无法直接连接。

## 1. 当前开发机（Homebrew PostgreSQL）

当前开发机已使用 PostgreSQL 17 创建 `moki_dev` 并执行全部 migration。DBeaver 可直接使用：

| 参数 | 当前开发机 |
| --- | --- |
| Host | `localhost` |
| Port | `5432` |
| Database | `moki_dev` |
| Username | 当前 macOS 用户名（本机为 `mhld001`） |
| Password | 按本机 PostgreSQL 认证配置填写；当前本机连接不要求密码 |
| SSL | `disable` |

数据库结构变化后，从 `server` 目录运行 Alembic migration：

```bash
cd server
.venv/bin/alembic upgrade head
```

## 2. 可选容器环境

在 `server` 目录中创建本地环境文件：

```bash
cp .env.example .env
```

把 `.env` 中的 `MOKI_DB_PASSWORD` 改为仅供本地开发使用的长随机密码，然后启动：

```bash
docker compose up -d postgres
docker compose ps
```

容器就绪后运行 `.venv/bin/alembic upgrade head` 创建或升级表结构。后续 schema 变更必须新增 Alembic migration，不要修改已经应用的版本。

## 3. DBeaver 连接参数

在 DBeaver 中选择 **Database → New Database Connection → PostgreSQL**，填写：

| 参数 | 默认值 |
| --- | --- |
| Host | `localhost` |
| Port | `5432`，或 `.env` 中的 `MOKI_DB_PORT` |
| Database | `moki_dev`，或 `.env` 中的 `MOKI_DB_NAME` |
| Username | `moki_local`，或 `.env` 中的 `MOKI_DB_USER` |
| Password | `.env` 中的 `MOKI_DB_PASSWORD` |
| SSL | 本地开发选择 `disable` |

默认 JDBC URL：

```text
jdbc:postgresql://localhost:5432/moki_dev
```

点击 **Test Connection**。如果 DBeaver 提示缺少 PostgreSQL JDBC Driver，允许它安装驱动后重新测试。

## 4. 查看表和 ER 图

连接成功后：

1. 展开 `moki_dev → Databases → moki_dev → Schemas → public → Tables`。
2. 选择 `users`、`profiles`、`auth_identities`、`auth_sessions` 以及各偏好字典和用户关联表。
3. 右键选择 **View Diagram**。

外键已经写入 migration，DBeaver 会显示：

```text
users 1 ── 0..1 profiles
users 1 ── 0..* auth_identities
users 1 ── 0..* auth_sessions
users 1 ── 0..* user_interests *..0 ── 1 interests
users 1 ── 0..* user_food_restrictions *..0 ── 1 food_restrictions
profiles * ── 0..1 meal_price_preferences
profiles * ── 0..1 dietary_preferences
users * ── * languages（通过 user_languages）
profiles * ── 0..1 social_preferences
plans 1 ── 0..* plan_memberships *..0 ── 1 users
plans * ── 1 users（通过 plans.host_id 标识发起人）
plans 1 ── 0..* plan_interests *..0 ── 1 interests
locations 1 ── 0..* venues
venues 1 ── 0..* plans
```

`email_auth_challenges` 在验证成功前不属于任何用户，因此不会直接关联 `users`。

计划参与关系通过 `plan_memberships` 保存。物理外键由
`plan_memberships.plan_id` 指向 `plans.id`、`plan_memberships.user_id`
指向 `users.id`；计划发起人由 `plans.host_id -> users.id` 单独表达，
`plan_memberships` 不再重复保存 Host 角色。

如果新建表后没有显示，右键 `Tables` 选择 **Refresh**，再重新打开图。

## 5. 常用检查 SQL

```sql
select id, email, status, created_at
from users
order by created_at desc;

select
    p.business_id,
    u.email,
    ai.provider,
    ai.verified_at,
    p.name,
    p.birth_date,
    mpp.name as meal_price_preference,
    dp.name as dietary_preference,
    sp.name as social_preference
from users u
left join auth_identities ai on ai.user_id = u.id
left join profiles p on p.user_id = u.id
left join meal_price_preferences mpp on mpp.id = p.meal_price_preference_id
left join dietary_preferences dp on dp.id = p.dietary_preference_id
left join social_preferences sp on sp.id = p.social_preference_id
order by u.created_at desc;
```

兴趣、食物禁忌和会话语言分别通过 `user_interests`、`user_food_restrictions`、`user_languages` 反向查询；不要把 ID 数组写回 `users` 或 `profiles`。

例如用户 10 同时选择“咖啡”和“徒步”，`user_interests` 中会有两行：

```text
user_id | interest_id
10      | 咖啡对应的 ID
10      | 徒步对应的 ID
```

同一个“咖啡”兴趣也可以被其他用户选择。食物禁忌同理。这两张表只保存“哪个用户选择了哪个选项”的关系；选项名称、描述等内容仍分别保存在 `interests` 和 `food_restrictions`。如果产品将来把这两个字段改成单选，才应改为在 `profiles` 中保存一个外键。

`interests.icon_path` 保存服务端托管的图标文件名，例如 `coffee.png`。`GET /api/v1/interests` 会根据当前请求域名将它转换为完整的 `iconUrl` 返回，iOS 客户端不内置或映射兴趣图标资源。迁移内置的 17 个兴趣时会同步写入名称、图标路径和展示顺序。

不要在 DBeaver 中保存生产环境密码，也不要让 App 直接连接 PostgreSQL。iOS App 只能通过服务端 API 访问数据。

## 6. 停止与重置容器

停止数据库但保留数据：

```bash
docker compose stop postgres
```

普通重启不会重新运行 migration。启动后执行 `.venv/bin/alembic upgrade head` 会安全地应用尚未执行的版本。需要全新本地数据库时，可删除 `moki_postgres_data` 数据卷后重建；该操作会永久删除本机开发数据，应先确认没有需要保留的内容。
