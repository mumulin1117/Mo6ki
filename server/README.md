# MoKi API

MoKi 服务端使用 Python 3.12、FastAPI、SQLAlchemy Async、Alembic、PostgreSQL 17 和 Redis。

## 本地启动

启动基础服务：

```bash
brew services start postgresql@17
brew services start redis
```

首次安装：

```bash
cd server
python3.12 -m venv .venv
.venv/bin/pip install -e '.[test]'
```

升级数据库并启动 API：

```bash
cd server
.venv/bin/alembic upgrade head
.venv/bin/uvicorn app.main:app --reload --host 127.0.0.1 --port 8001
```

可用地址：

- API 文档：http://127.0.0.1:8001/docs
- 接口调用日志：http://127.0.0.1:8001/admin/logs/
- 存活检查：http://127.0.0.1:8001/api/v1/health/live
- 就绪检查：http://127.0.0.1:8001/api/v1/health/ready

本地配置保存在不会提交的 `.env` 中；可共享配置模板为 `.env.example`。

## 邮箱登录

MoKi 使用邮箱验证码登录，不提供密码登录或独立注册接口。用户在 App 输入邮箱并点击继续后，客户端自动调用：

```http
POST /api/v1/auth/email/code
Content-Type: application/json

{"email":"user@example.com"}
```

普通验证码以规范化邮箱为键临时保存在 Redis 中，并由 TTL 自动过期；重发会覆盖旧验证码。提交邮箱和验证码即可登录，首次成功登录会在同一数据库事务中创建用户、邮箱身份和空白资料：

```http
POST /api/v1/auth/sessions/email
Content-Type: application/json

{"email":"user@example.com","code":"123456"}
```

本地开发可通过 `MOKI_EMAIL_UNIVERSAL_CODE` 配置万能验证码。它只在登录验证时直接放行，不会在发送阶段生成，也不会写入 Redis 或数据库；使用万能验证码不要求事先发送普通验证码。

登录成功只返回一个字符串 token，没有过期时间或 refresh token。服务端在 `auth_sessions` 中只保存 token 哈希，并且每个用户仅保留一个有效 token；再次登录会替换旧 token。iOS 将 token 写入 `UserDefaults`，后续请求携带：

```http
Authorization: Bearer <token>
```

退出登录调用：

```http
DELETE /api/v1/auth/sessions/current
Authorization: Bearer <token>
```

服务端删除当前会话后，iOS 清除 `UserDefaults` 中的 token。客户端即使遇到网络错误也应完成本地清除。

登录响应中的 `user.profileCompleted` 由基础资料和用餐偏好是否完成共同决定。第一步通过 `GET /api/v1/interests` 获取兴趣标签，第二步通过 `GET /api/v1/profile-preferences` 获取预算、饮食方式、忌口、语言和社交偏好，首次进入不默认选中任何偏好。前两步只在客户端暂存，最后统一调用 `PUT /api/v1/me/profile`，在一次数据库事务中保存完整资料。

认证相关环境变量示例和验证码 TTL 见 `.env.example`。本项目没有 `/auth/sessions/refresh` 接口，也不使用 challenge ID 或验证码消费状态。

受保护接口返回 401 时，iOS 统一清除 `UserDefaults` 中的 token 并回到登录流程。主动退出即使网络请求失败也完成本地退出；账号删除只有在服务端确认删除后才清理本地资料。

## Apple 登录与账号删除

Apple 登录会把客户端取得的 identity token 和一次性 authorization code 发送到服务端。服务端使用 `MOKI_APPLE_CLIENT_ID`、`MOKI_APPLE_TEAM_ID`、`MOKI_APPLE_KEY_ID` 和 `MOKI_APPLE_PRIVATE_KEY` 向 Apple 换取 refresh token，并使用 `MOKI_APPLE_TOKEN_ENCRYPTION_KEY` 加密保存。Apple 用户删除账号时，服务端先调用 Apple `/auth/revoke`，成功后再执行本地账号删除；迁移前没有 refresh token 的 Apple 账号必须先重新登录一次。

## 审核与安全

`/api/v1/moderation` 提供用户申诉、安全事件提交和管理审核接口。管理接口要求 `X-Admin-Key`，值由 `MOKI_MODERATION_ADMIN_API_KEY` 配置，并使用 `X-Admin-Actor` 写入审核人标识。举报支持待审核、审核中、已解决和驳回；账号动作支持限制、封禁和恢复；安全事件支持分级、分派、升级与结案，所有账号动作均写入审计记录。

## 接口调用日志

服务端会记录 `/api/v1` 下的 HTTP 接口调用，并在管理网页中展示请求时间、中文接口说明、状态码、耗时，以及已登录调用用户的 ID、邮箱和昵称。邮箱与昵称以请求发生时的审计快照保存，因此用户后续修改资料或删除账号不会改变历史日志中的调用者信息。日志不保存请求体、Authorization 或明文 token；查询参数中的验证码、密码及 token 类字段会自动脱敏。日志管理接口自身不进入日志，避免页面轮询产生干扰数据。

执行数据库升级并启动 API，然后访问：

```text
http://127.0.0.1:8001/admin/logs/
```

日志网页无需密钥即可直接访问。日志支持按时间、请求方法、响应状态、中文接口、用户邮箱/昵称/ID、请求路径和最小耗时筛选；点击记录可查看请求 ID、Trace ID、客户端信息及错误详情。接口中文目录在服务启动时根据 FastAPI 路由同步，接口应优先通过 `summary` 提供准确的中文业务描述。由于日志中包含用户与请求信息，生产环境对公网开放前应在反向代理或内网层增加访问控制。

## 用户头像

当前用户通过 `PUT /api/v1/me/profile/avatar` 的 `file` multipart 字段上传头像。接口接受 JPEG、PNG 和 WebP，默认上限为 5 MB，并将文件写入阿里云 OSS。访问密钥只通过 `MOKI_OSS_ACCESS_KEY_ID` 和 `MOKI_OSS_ACCESS_KEY_SECRET` 环境变量注入；Endpoint、Bucket、对象前缀和可选 CDN/自定义域名见 `.env.example`。数据库只保存最终 HTTPS URL。

## 礼物图片

礼物图片可通过 `MOKI_GIFT_ASSET_BASE_URL` 配置为 OSS 或 CDN 目录，例如 `https://bucket.example.com/gifts`。礼物目录、聊天记录和 WebSocket 消息会统一使用该目录拼接数据库中保存的图片文件名。未配置时回退到服务端的 `/assets/gifts/` 静态目录，便于本地开发。

## 数据库 migration

已有数据库升级：

```bash
.venv/bin/alembic upgrade head
```

修改 SQLAlchemy model 后生成新版本：

```bash
.venv/bin/alembic revision --autogenerate -m "describe change"
```

检查 model 与当前数据库是否一致：

```bash
.venv/bin/alembic check
```

旧的 `database/migrations/0001_identity.sql` 仅作为首版 SQL 参考；从现在起以 Alembic migration 为唯一 schema 变更入口。
