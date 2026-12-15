# Mo6ki 服务端架构设计（MVP）

状态：Draft 0.1  
日期：2026-10-23

## 1. 目标与边界

Mo6ki 的核心不是“餐厅点评”，而是以线下计划为中心的本地社交产品。MVP 服务端需要完整支撑以下闭环：

1. 用户注册并创建基础档案。
2. 浏览附近、时间合适且未满员的计划。
3. 创建午餐、晚餐、咖啡或其他本地活动。
4. 申请加入，由发起人接受或拒绝。
5. 参与者在见面前进入计划群聊。
6. 用户可以发动态，并能举报、拉黑和退出计划。
7. 系统发送加入结果、聊天和计划变更通知。

第一阶段不做复杂推荐算法、支付、餐厅预订、直播、端到端加密和微服务拆分。

## 2. 推荐技术方案

采用**模块化单体**，先保证边界清晰和交付速度，用户量与团队规模真正需要时再拆服务。

| 层级 | 推荐 | 原因 |
| --- | --- | --- |
| API | Python 3.12 + FastAPI，REST `/api/v1` | 与 MivCa 技术栈一致，可复用开发、部署和排错经验 |
| 数据库 | PostgreSQL + PostGIS | 事务、社交关系和附近检索都适合关系数据库 |
| ORM 与迁移 | SQLAlchemy Async + Alembic | 类型化 model、异步连接和可追踪的 schema 版本 |
| 缓存与任务 | Redis；任务 worker 在需要时独立进程部署 | 限流、验证码、异步通知和定时任务 |
| 实时消息 | FastAPI WebSocket | 聊天和计划状态更新；离线仍以数据库为准 |
| 文件 | S3 兼容对象存储 + CDN | 头像、动态图片和聊天媒体走签名上传 |
| 推送 | APNs | iOS 离线通知 |
| 部署 | Uvicorn/Docker；API 与 Worker 分进程 | 保持开发简单，同时隔离异步任务 |
| 观测 | OpenTelemetry + Sentry + 结构化日志 | 请求追踪、崩溃和审计 |

服务端保持可移植，不把核心业务规则写进云厂商专有触发器。早期可使用托管 PostgreSQL、Redis 和对象存储降低运维成本。

## 3. 模块边界

```text
iOS App
  ├── REST API ── API Application
  │                 ├── Identity & Sessions
  │                 ├── Profiles & Interests
  │                 ├── Plans & Membership
  │                 ├── Discovery
  │                 ├── Chat
  │                 ├── Feed
  │                 ├── Safety & Moderation
  │                 └── Notifications
  └── WebSocket ── Realtime Gateway
                       │
             PostgreSQL/PostGIS ─ Redis ─ Object Storage
                       │
                    Worker ── APNs / moderation jobs
```

模块可以共享一个数据库实例，但只能通过已定义的应用服务修改其他模块的数据，避免逐渐变成无边界的大型代码库。

## 4. 核心产品规则

### 4.1 计划与加入

- 计划由一个用户发起，包含类型、标题、地点、开始时间、人数上限和可选标签。
- 默认采用“申请—审批”模式；发起人也可开启自动接受。
- 发起人始终占一个席位；只有 `accepted` 成员占用名额。
- 满员、已取消、已结束或已封禁的计划不能再接受新成员。
- 修改时间或地点后，向所有已接受成员发送通知并记录变更。
- 用户退出后保留成员记录和审计信息，不做物理删除。
- 计划在开始时间后进入 `in_progress`，在约定结束时间后进入 `completed`；均由幂等定时任务推进。

### 4.2 聊天

- 每个计划对应一个群聊；申请者只有被接受后才能读写。
- 消息按会话内单调递增的序号分页，客户端用游标增量同步。
- 删除消息采用软删除；被举报内容在审计表保留受限副本。
- WebSocket 只负责低延迟分发，REST/数据库是最终事实来源。

### 4.3 附近发现与隐私

- 数据库保存地点坐标，但普通发现接口只返回模糊区域、距离区间和公开地点信息。
- 私人地址不允许作为 MVP 见面地点；创建计划时提示选择公共场所。
- 精确位置不用于持续追踪，客户端只在用户主动刷新附近内容时上传位置。
- 拉黑关系双向生效：双方互不可发现、申请、聊天或查看动态。

## 5. 数据模型

用户等高频关系表使用 `bigint identity` 作为内部主键。用户资料另设从 `60000` 开始的自增 `bigint` 业务 ID 用于公开展示和查找，但不得用于权限判断。所有时间使用 UTC `timestamptz`；表默认包含 `created_at`、`updated_at`。API 不返回内部顺序 ID。

| 表 | 关键字段 | 说明 |
| --- | --- | --- |
| `users` | `id`, `email`, `status`, `email_verified_at`, `last_active_at` | `id` 为内部用户 ID；凭据不放在本表 |
| `auth_identities` | `id`, `user_id`, `provider`, `provider_subject`, `verified_at` | 邮箱/Apple 登录身份；邮箱身份只在验证码通过后创建，Apple 使用已验证的 `sub` |
| `auth_sessions` | `id`, `user_id`, `token_hash`, `created_at` | 永久登录 token；每个用户仅保留一条会话，重新登录会替换旧 token |
| `profiles` | `user_id`, `business_id`, `name`, `birth_date`, `avatar_url`, `meal_price_preference_id`, `dietary_preference_id`, `social_preference_id`, `food_restriction_notes` | `user_id` 同时是主键和外键；`business_id` 从 60000 开始唯一自增，用于公开展示；头像保存完整 HTTP(S) URL |
| `interests` | `id`, `code`, `name`, `icon_path`, `description`, `sort_order`, `is_active` | 管理端维护的兴趣字典；API 将服务端图标路径转换为 `iconUrl` 返回 |
| `user_interests` | `user_id`, `interest_id` | 用户兴趣多对多 |
| `meal_price_preferences` | `id`, `code`, `name`, `description`, `sort_order`, `is_active` | 用餐价格偏好字典 |
| `dietary_preferences` | `id`, `code`, `name`, `description`, `sort_order`, `is_active` | 饮食偏好字典 |
| `food_restrictions` | `id`, `code`, `name`, `description`, `sort_order`, `is_active` | 食物禁忌字典 |
| `user_food_restrictions` | `user_id`, `food_restriction_id` | 用户食物禁忌多对多 |
| `languages` | `id`, `code`, `name`, `description`, `sort_order`, `is_active` | 主要语言字典 |
| `user_languages` | `user_id`, `language_id` | 用户会话语言多对多 |
| `social_preferences` | `id`, `code`, `name`, `description`, `sort_order`, `is_active` | 社交偏好字典 |
| `venues` | `id`, `provider`, `provider_place_id`, `name`, `city_code`, `area_name`, `address` | 计划地点和发现页展示区域 |
| `plans` | `id`, `public_id`, `venue_id`, `kind`, `title`, `description`, `cover_image_url`, `starts_at`, `ends_at`, `capacity`, `join_policy`, `status`, `estimated_price_min`, `estimated_price_max`, `currency_code`, `version` | 线下计划；`status` 为隐藏生命周期状态，`version` 用于并发更新 |
| `plan_interests` | `plan_id`, `interest_id` | 计划标签 |
| `plan_memberships` | `plan_id`, `user_id`, `role`, `status`, `message`, `decided_at`, `activated_at` | 计划和用户的唯一关系来源；唯一键 `(plan_id,user_id)` |
| `conversations` | `id`, `plan_id`, `last_message_seq` | MVP 每个计划一个会话 |
| `conversation_members` | `conversation_id`, `user_id`, `joined_at`, `last_read_seq` | 会话权限和已读位置 |
| `messages` | `id`, `conversation_id`, `sender_id`, `seq`, `type`, `body`, `media_key`, `deleted_at` | 唯一键 `(conversation_id,seq)` |
| `posts` | `id`, `author_id`, `body`, `visibility`, `status` | 动态；MVP 仅公开或仅参与者可见 |
| `post_media` | `id`, `post_id`, `storage_key`, `sort_order` | 图片元数据 |
| `blocks` | `blocker_id`, `blocked_id`, `reason` | 唯一键 `(blocker_id,blocked_id)` |
| `reports` | `id`, `reporter_id`, `target_type`, `target_id`, `reason`, `details`, `status`, `snapshot` | 举报及当时内容快照 |
| `device_tokens` | `id`, `user_id`, `platform`, `token_hash`, `environment`, `last_seen_at` | APNs 设备注册 |
| `notifications` | `id`, `user_id`, `type`, `payload`, `read_at` | App 内通知盒 |
| `audit_events` | `id`, `actor_id`, `action`, `entity_type`, `entity_id`, `metadata` | 敏感操作审计 |

关键索引：

- `plans(status, starts_at)`：未来计划列表。
- `plan_memberships(user_id, status)`：我的计划和待处理申请。
- `messages(conversation_id, seq DESC)`：聊天游标分页。
- `posts(created_at DESC)`：时间流。
- `blocks(blocker_id, blocked_id)` 及反向查询索引：所有读取路径过滤拉黑关系。

计划和用户在业务上是多对多关系，物理外键只由依赖表
`plan_memberships` 单向指向 `plans` 和 `users`。发起人同样保存在
`plan_memberships` 中，通过 `role = 'host'` 表达；`plans` 和 `users`
均不保存反向 ID 或 ID 数组。

## 6. API v1 草案

统一前缀 `/api/v1`，使用 JSON。列表采用不透明 cursor；写请求支持 `Idempotency-Key`；错误格式统一为：

```json
{
  "error": {
    "code": "PLAN_FULL",
    "message": "This plan has no seats left.",
    "requestId": "req_...",
    "details": {}
  }
}
```

### 身份与档案

- App 必须登录后使用；首次成功登录即完成账号注册，不提供独立注册流程。
- 支持邮箱验证码与 Sign in with Apple，不保存邮箱密码。
- `users.id` 是数据库内部用户 ID，只在服务端和外键中使用。
- `profiles.business_id` 是提供给 App 和 API 的唯一公开编号，从 `60000` 开始自增；权限判断始终使用认证用户对应的内部 `users.id`。
- 邮箱统一转为小写后比较；Apple 私密转发邮箱按普通邮箱保存。
- Apple 身份以客户端从 identity token 解出的 `sub` 作为稳定标识；Apple 返回的私密转发邮箱和首次授权姓名写入用户及共享主键资料。当前按产品要求在邮箱一致时合并既有账号，生产环境仍应增加 Apple 公钥验签后再允许该合并。
- 用户输入邮箱并点击继续后，App 自动调用验证码发送接口；普通验证码以邮箱为键暂存在 Redis，并通过 TTL 自动过期，新验证码覆盖旧验证码。
- 服务端通过环境变量配置万能验证码。万能验证码只在登录校验时比较，匹配后直接放行；它不在发送阶段生成、不写入 Redis 或数据库，也不要求存在普通验证码记录。
- 普通验证码在有效期内允许重复校验，不引入 `challengeId`、消费状态或失败次数。发送与验证接口仍应按邮箱和 IP 做基础限流。
- 验证码发送接口无论邮箱是否已注册都返回相同结果，避免泄露账号是否存在。
- 验证成功后，创建或查找邮箱身份；若为首次登录，则在同一事务内创建用户、身份和空白资料，避免出现半成品账号。
- 登录成功后返回一个普通字符串 token。token 不因时间自动过期，服务端只保存其哈希；同一用户再次登录时替换旧 token。
- iOS 将 token 持久化到 `UserDefaults`，后续请求使用 `Authorization: Bearer <token>`。主动退出时先调用退出接口使服务端 token 失效，并清除本地 `UserDefaults`。

- `POST /auth/email/code`：向规范化邮箱发送验证码，返回发送状态和重试时间。
- `POST /auth/sessions/email`：提交邮箱与验证码；普通验证码从 Redis 校验，万能验证码直接放行；账号不存在时同时完成注册。
- `POST /auth/sessions/apple`：接收 identity token、authorization code、Apple `sub`、邮箱和首次授权姓名；服务端用 authorization code 向 Apple 换取并加密保存 refresh token，身份不存在时原子创建账号与资料，同邮箱账号存在时绑定 Apple 身份。
- `DELETE /auth/sessions/current`：删除当前用户的服务端 token；客户端无论请求结果如何都应清除本地 token。
- `DELETE /me`：Apple 用户先通过 Apple revoke endpoint 撤销 refresh token，再删除服务端账号和关联数据。
- `GET /me`、`PUT /me/profile`。
- `GET /interests`、`GET /profile-preferences`。

### 审核、申诉与安全事件

- 用户举报和餐局举报统一包含分类、详情、审核状态、审核时间和处理说明。
- `POST/GET /moderation/appeals`：提交和查询当前用户的账号申诉，同一用户同时只能有一个未结申诉。
- `POST/GET /moderation/safety-events`：提交和查询安全事件；威胁和自伤类事件默认标记为高优先级。
- `/moderation/admin/*` 使用独立管理密钥鉴权，可处理举报、审核申诉、分级和分派安全事件，并对用户执行限制、封禁和恢复。
- 所有账号状态动作写入 `moderation_actions` 审计表；封禁同时撤销现有服务端会话。

### 计划与发现

- `GET /plans?lat=&lng=&radius=&from=&to=&kind=&cursor=`。
- `POST /plans`、`GET /plans/{planId}`、`PATCH /plans/{planId}`。
- `POST /plans/{planId}/cancel`。
- `POST /plans/{planId}/join-requests`。
- `GET /plans/{planId}/join-requests`（仅发起人）。
- `POST /plans/{planId}/join-requests/{userId}/accept`。
- `POST /plans/{planId}/join-requests/{userId}/reject`。
- `DELETE /plans/{planId}/membership`：退出或撤回申请。
- `GET /me/plans?role=host|member&status=`。

### 聊天

- `GET /conversations`。
- `GET /conversations/{id}/messages?before=&limit=`。
- `POST /conversations/{id}/messages`。
- `POST /conversations/{id}/read`。
- WebSocket 事件：`message.created`、`message.deleted`、`membership.updated`、`plan.updated`。

### 动态、通知与安全

- `GET /feed`、`POST /posts`、`DELETE /posts/{id}`。
- `POST /uploads`：创建受限类型、大小和有效期的签名上传。
- `GET /notifications`、`POST /notifications/read`。
- `POST /blocks`、`DELETE /blocks/{userId}`、`GET /blocks`。
- `POST /reports`。
- `POST /devices`、`DELETE /devices/{id}`。
- `DELETE /me`：账号删除流程。

## 7. 一致性与并发

“接受加入”必须在单个数据库事务中完成：

1. 锁定计划行。
2. 验证计划状态和发起人权限。
3. 重新统计 `accepted` 席位。
4. 若有空位，更新成员状态并加入会话。
5. 写入 outbox 事件后提交。

通知、推送和 WebSocket 分发由 worker 消费 outbox，失败可重试。这样不会出现数据库已成功但通知事件永久丢失。所有 worker handler 必须幂等。

## 8. 鉴权、安全与合规基线

- 登录 token 是无时间过期字段的高熵随机字符串；数据库只保存哈希，不提供 refresh token 或刷新接口。
- 每个用户只保留一个有效 token。重新登录会替换旧 token，主动退出会删除对应会话；用户被停用后，即使持有旧 token 也不得访问受保护资源。
- 所有资源在服务端做对象级权限检查，绝不依赖客户端隐藏按钮。
- 验证码、登录、发消息、建计划和举报均有用户/IP/设备维度限流。
- 图片上传后异步做格式校验、去除 EXIF 和内容审核，通过前不公开。
- 当前 MVP 不建设通用敏感字段日志脱敏层；认证流程没有业务需要时不主动新增 token 或验证码日志。
- 未成年人政策、最低使用年龄、账号数据导出/删除期限需在上线地区确定后固化。
- 管理员操作使用独立角色、强制 MFA，并写不可变审计日志。
- 举报目标使用类型白名单，不根据客户端传入值拼接表名或 SQL。

## 9. 推荐接口的排序策略

MVP 不上机器学习。先用可解释规则排序并记录曝光数据：

```text
score = 时间适配度 + 距离衰减 + 兴趣重合 + 剩余席位加分
        - 重复曝光惩罚 - 风控惩罚
```

查询先按时间、状态、距离做候选过滤，再在应用层对有限候选打分。禁止返回拉黑关系、已满员、过期、本人已拒绝或风控不可见的计划。

## 10. 可观测性与运营

- 每个请求生成 `request_id`，贯穿 API、数据库慢查询、任务和推送日志。
- 关键指标：注册完成率、计划创建率、申请率、接受率、成行率、举报率、消息投递延迟。
- 审核后台 MVP：举报队列、用户/计划/动态详情、限制/封禁、操作审计。
- 健康检查分为存活 `/health/live` 和依赖就绪 `/health/ready`。
- 每日加密备份；定期演练恢复，不把“有备份”等同于“可恢复”。

## 11. 分阶段交付

### Phase 0：工程基础（2–3 天）

- 服务端工程、Docker Compose、本地 PostgreSQL/Redis。
- PostgreSQL 仅绑定本机端口，并提供 DBeaver 连接与 ER 图说明；生产环境禁止公开数据库端口。
- 配置校验、数据库迁移、日志、错误模型、CI。
- OpenAPI 生成与 iOS client contract 验证。

### Phase 1：可注册、可建计划（1 周）

- 身份、档案、兴趣、地点、计划 CRUD。
- 附近发现与“我的计划”。
- 基础权限、限流和测试。

### Phase 2：可成行（1 周）

- 加入申请、审批、容量并发控制。
- 会话、文本消息、APNs 通知。
- 拉黑规则贯穿发现、成员和聊天。

### Phase 3：社区与上线基线（1 周）

- 动态与图片上传。
- 举报、审核后台、账号删除。
- 观测、备份恢复、压力与安全测试。

## 12. 上线前需要确认的产品决策

1. 登录方式：Apple、手机号、邮箱，还是组合。
2. 首发国家/地区与最低使用年龄。
3. 加入计划默认审批还是默认自动加入。
4. 地点数据供应商与其展示/缓存条款。
5. 是否允许一对一计划，以及性别/年龄筛选是否存在。
6. 动态对所有用户可见，还是只对同城/参与者可见。
7. 计划结束时间是必填、由类型推算，还是由发起人结束。

## 13. 下一步

确认第 12 节中的产品选择后，下一份可执行产物应是：

1. OpenAPI 3.1 合约（先覆盖身份、档案、计划和加入）。
2. PostgreSQL migration 与关系图。
3. FastAPI 模块骨架、Docker Compose 和健康检查。
4. “创建计划—申请—接受”集成测试，作为第一条端到端业务链路。
