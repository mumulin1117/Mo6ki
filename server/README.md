# Mivya API

Mivya 服务端使用 Python 3.12、FastAPI、SQLAlchemy Async、Alembic、PostgreSQL 17 和 Redis。

## iOS 包内 H5 接入和发布顺序

1. 维护时打开 [Mivya 工程](../iOS/MoKi.xcodeproj)，使用 MoKi 共享方案编译。与 iOS 目录同级的 `MuietCafeWorkCorner` 保存可编辑的 H5。构建前按首页引用顺序合成 2x、3x 页面并计算内容安全策略摘要，自动同步 [PNG 资源](../iOS/MoKi/MuietCafeWorkCorner.png) 和配套密钥。交付方式见 [iOS 工程交付](../IOS_HANDOFF.md)。
2. WKWebView 直接载入包内首页，每个容器都有独立的入口路径。Debug 和 Release 均通过 `https://data.mo6kiburst.site` 访问正式 API，通过 `wss://data.mo6kiburst.site` 连接聊天服务。启动本机 API 不会切换 iOS 环境。使用 Xcode 运行 App 时，登录、发消息及其他写入均作用于正式环境。
3. 聊天服务仍需要支持下文的浏览器子协议，反向代理需要转发 Upgrade 和 Sec-WebSocket-Protocol 及协议协商响应。旧版客户端继续通过请求头鉴权。不要在网址、日志或浏览器持久存储里写入令牌。

聊天仍使用 `/api/v1/chats/ws`。H5 协商 `moki.auth.v1` 后须在 5 秒内发送首帧 `{"type":"auth","token":"<会话令牌>"}`。服务器校验成功后才将连接注册到该用户并返回 `{"type":"auth.ready"}`，失败时以 4401 关闭。后续消息和礼物帧沿用旧格式。旧客户端的请求头鉴权不需要首帧。

新版好友资料和聊天需要先执行 `alembic upgrade head`，再启动同版本 API。本地开发入口会在独立数据库中自动升级。共同用餐次数只计算双方实际参与且已完成的饭局。新用户的「隐藏共同饭局明细」默认关闭，已有用户保留原设置。关闭时，好友可以查看双方共同参加并完成的最近 50 场饭局。开启后，好友只能看到共同用餐次数。邀请角标、改期和取消提醒由账号的应用内通知开关控制，不申请系统推送权限。关闭提醒不影响饭局数据同步。

创建饭局时可随原有请求提交 `coverJpegBase64`。H5 会将封面最长边缩至不超过 1440 像素，每张 JPEG 限制为 1.5 MiB。封面随饭局入库，公开放出的饭局、本人参加或受邀的饭局按权限通过 `GET /api/v1/plans/{plan_id}/cover` 读取。历史外链封面继续使用原地址。

私聊通过 `POST /api/v1/chats/images` 发送最多 5 MiB 的 JPEG。文件随消息保存在数据库中，须预留数据库和备份空间。会话列表和消息记录不携带图片二进制内容。会话成员通过鉴权后的 `GET /api/v1/chats/images/{message_id}` 按需读取，不使用公共资源地址。已读回执通过 `peerReadSeq` 和 `conversation.read` 事件同步。

聊天气泡使用 `GET /api/v1/chats/images/{message_id}?thumbnail=true`，点开大图时再请求原图。会话末条消息为图片时，列表返回 `lastImageId` 供进入聊天时并行加载。新旧图片共用按需缩放流程，正常预览的长边不超过 640 像素。原文件更小或无法缩放时沿用原图。服务端在内存中短暂复用缩略图，每次请求仍校验权限。客户端的图片缓存仅限当前登录账号，不持久化图片。

发布此版本前安装 `pyproject.toml` 声明的 Pillow 依赖，再更新 API 和客户端。无需数据库迁移或批量处理历史图片。旧客户端不带缩略图参数时继续获取原图。

## 拉黑与解除拉黑

拉黑只写入黑名单并撤销双方待处理的好友申请，保留已建立的好友关系、会话、消息和已读序号。任一方向存在拉黑记录时，双方均不显示为好友，不能读取私聊记录和图片、发送消息、送礼、通话或发出新的饭局邀请。解除最后一条拉黑记录后，原关系和原会话重新可见。单独删除好友或在设备上左滑删除会话的操作仍然有效。

本次变更无需迁移数据库。旧版拉黑时已删除的好友关系不会根据历史私聊自动重建。服务端通过 `friends.changed` 通知双方设备刷新，可选的 `unavailableConversationId` 用于及时移除已失效的会话缓存。先更新服务端，再安装新版客户端。

## 饭局管理、通话与安全

本版迁移为 `50cb96a228e4`。部署常规服务前需备份数据库，升级至最新迁移后再切换 API。下方接口均以 `/api/v1` 为前缀。

- 发起人通过 `PATCH /plans/{id}` 提交详情中的版本号并更新饭局，未提交新封面时保留原图。修改时间、餐厅或地址会清空预订和出席确认。追加好友用 `POST /plans/{id}/invitations`，整场取消用 `POST /plans/{id}/cancel`，取消后保留参与记录。操作成功后通过 `plan.changed` 通知关联账号重新读取状态。
- 公开饭局和邀请制饭局均以实际有效人数含发起人计算，满员才成桌。发起人默认出席，其他成员均确认后，从开餐前 30 分钟起开放签到。首位签到后进入进行中，已签到的发起人可结束。参与者通过 `PUT /plans/{id}/feedback` 保存自己的反馈，其他人不可读取。
- 前台视频通话复用好友聊天的登录连接。服务端仅转发信令，双方用 WebRTC 交换音视频。连接和通话状态在进程内维护，当前使用单个 API 进程。离线、进入后台、断开连接或移除好友会结束或拒绝呼叫。没有接入系统级来电或离线推送。
- 默认不使用第三方中继。直连需要设备网络互通。跨网时可在本地 `server/.local/.env` 或部署环境提供 `MOKI_RTC_STUN_URL`、`MOKI_RTC_TURN_URL` 及 `MOKI_RTC_TURN_SECRET`。TURN 服务需支持基于共享密钥的临时凭据。密钥只留在服务端，客户端接收限时凭据。
- 通知和共同用餐隐私分别通过 `PATCH /me/profile/dinner-notifications` 和 `PATCH /me/profile/dinner-privacy` 保存。用户与饭局举报沿用各自的举报接口。客服记录由 `POST /moderation/support` 和 `GET /moderation/support` 提交和读取，旧版设备上的个人备忘不会自动上传。客服人员通过已有管理鉴权访问 `GET /moderation/admin/support` 和 `PUT /moderation/admin/support/{request_id}/reply`。本地调试时管理入口只允许在 Mac 上访问。

## 在 Mac 上独立运行本地 API

1. 双击 `server/启动本地服务.command`。窗口打开期间服务持续运行，按 Ctrl+C 停止 API。重复启动会让已有本地进程平稳退出，保留数据库并刷新连接地址。可以通过 `http://127.0.0.1:8001/api/v1/health/ready` 查看本地服务状态。
2. 直接向本地 API 请求验证码，再双击 `server/查看本地验证码.command`。本地开发收件箱 `server/.local/最新验证码.txt` 只保留最后一次请求的收件人和六位随机码，不向外发信。默认有效期 10 分钟，60 秒后可重发。iOS 客户端无法使用本地账号和验证码。

此入口需要 Python 3.12 虚拟环境及项目依赖、PostgreSQL 17（含 citext 和 pgcrypto）和 Redis 6.2 以上。它优先使用 `~/.local/share/mo6ki/local-server` 中的工具，找不到时从 PATH 读取。数据库和 Redis 仅使用该用户目录内的 Unix 套接字。第一次启动会初始化独立的 moki_dev 并运行迁移，不读取线上数据库地址。

`server/.local/` 下的开发密钥、验证码及本地配置均不可提交或分发。HTTP 不加密，仅在可信内网使用虚构测试数据。外部的 MOKI 环境变量会在此入口被清除。Apple 登录仍须在 `server/.local/.env` 单独配置下文所列 Apple 参数，开发收件箱不替代 Apple 授权。

本地启动入口会在数据库迁移后，将 `moki_dev` 的 $0.99（155 金币）和 $1.99（325 金币）两档切换到 `zww_1` 和 `zww_2`。原商品保留供历史订单引用，其他五档不变。正式环境的商品目录仍由通用迁移维护。

当前服务端保存收据并对交易号去重，尚未向 Apple 校验收据。测试余额变化只能说明本地入账流程完成。

## 手动启动常规 API（独立配置数据库与 SMTP）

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

## 登录注册与发布顺序

1. 在服务端执行 `.venv/bin/alembic upgrade head`，先给 `profiles` 增加规则版本和确认时间。历史账号不补写确认记录。Redis 需要支持 GETDEL 命令（6.2 及以上）。
2. 通过部署环境注入 SMTP 和 Apple 密钥，再发布新版 API。新 App 使用独立的邮箱验证路径，避免误连旧版服务时提前建号。
3. 用启用 Sign in with Apple 的签名配置发布客户端。App 的 `MoKiAppleSignInEnabled` 控制入口。老版 App 可继续通过 `/auth/sessions/email` 登录已完成资料的用户，新注册、Apple 登录和未完成资料的用户需升级。

### App 语言

iOS 从系统首选语言中匹配英语、西班牙语和简体中文，也支持为 App 单独指定语言。没有匹配项时使用英语。所有语言的桌面名称统一为「Mivya」。H5 请求中的 `Accept-Language` 使用 `en`、`es` 或 `zh-Hans`。验证码邮件、资料选项、城市、兴趣和邀请详情使用同一语言。三种语言的隐私政策与用户协议均打包在 App 内，更新官网条款时请同步更新 `MuietCafeWorkCorner/privacy.html` 和 `MuietCafeWorkCorner/terms.html`，并重新发布客户端。

创建饭局时，只有空白的默认名称按创建者语言生成。已保存的标题、昵称、个人简介和聊天内容保留原文。会话列表通过 `lastMessageType` 标明末条消息的类型，客户端只对礼物类型转换礼物名称。

本次语言更新复用现有的翻译表，不增加数据库迁移。先发布 API，再发布客户端。只更新客户端时，旧服务仍可能发出西班牙语邮件或返回未翻译的资料。

### 邮箱

普通用户使用 `MOKI_SMTP_HOST`、`MOKI_SMTP_FROM`、`MOKI_SMTP_USERNAME` 和 `MOKI_SMTP_PASSWORD`。默认使用端口 465 的 TLS 连接。若服务商使用 STARTTLS，设置 `MOKI_SMTP_PORT=587` 与 `MOKI_SMTP_STARTTLS=true`。服务未配置或投递失败返回 503，SMTP 受理不保证收件箱送达。

- `POST /api/v1/auth/email/code` 接收 email，返回 sent、retryAfterSeconds、expiresInSeconds。默认有效期 600 秒，重发间隔 60 秒。限频返回 429 和剩余时间。
- `POST /api/v1/auth/verify/email` 接收 email、六位字符串 code。错误、过期、五次错误分别返回 code_invalid、code_expired、code_attempts_exceeded。重发成功后旧码失效，验证成功即原子消费。

### Apple 审核测试账号

使用单独的测试账号，先通过正常邮箱注册完成资料、偏好和规则确认。仅在服务端部署环境设置以下前三项，按需开启第四项，重启所有 API 实例后生效。固定码保留开头的零，不写入客户端、日志或仓库。

| 环境变量 | 值 |
| --- | --- |
| `MOKI_APP_REVIEW_EMAIL` | 测试账号已验证的完整邮箱 |
| `MOKI_APP_REVIEW_BUSINESS_ID` | 同一账号在 `GET /api/v1/me` 响应中的 `businessId`，对应 `profiles.business_id` |
| `MOKI_APP_REVIEW_CODE` | 为此账号单独生成的六位数字验证码 |
| `MOKI_APP_REVIEW_SEND_EMAIL` | 默认 `false`。设为 `true` 后，仅向指定审核邮箱额外发送随机验证码 |

开启双码登录后，每次请求须由 SMTP 受理才会生效。固定码和邮件随机码共用有效期和五次错误上限，任意一个验证成功后，本次请求立即失效。固定码仍须匹配已验证的邮箱及账号编号。邮件随机码走普通邮箱登录流程。投递失败时保留上一次仍有效的请求。

审核员先勾选协议，选择「Continue with email」或「Continuar con correo」，输入审核邮箱并点「Continue」或「Continuar」，在验证码页输入固定码。每次登录仍需从邮箱页面发起请求，无需收取邮件。请求沿用验证码有效期、重发冷却及五次错误限制。请求过期后重新发起即可，审核码不变。审核登录仅适用于已配置的主账号，无法绑定其他身份或登录其他邮箱。新账号注册须单独开启下文的临时录屏配置。

在 [App Store Connect 的审核信息](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/) 中提供测试账号的登录凭据，可将以下说明放入 Notes。

> Accept the agreement and select “Continue with email” (“Continuar con correo”). Enter the demo email and tap “Continue” (“Continuar”). Enter the six-digit code provided in the password field. No email access is required. If the code expires, tap “Resend code” (“Reenviar código”) and enter the same code.

审核期间保持账号和配置有效。关闭时清空审核码并将审核编号设为 0，重启所有 API 实例。关闭期间审核会话不能通过后续鉴权。再次启用前可通过普通邮箱登录该测试账号来替换原会话。

### 临时录屏注册

默认关闭。仅当审核主账号有效时，才可在 `MOKI_APP_REVIEW_REGISTRATION_EMAILS` 中配置其 Gmail 子地址。仅允许同一用户名的 `+review1` 和 `+review2`，按完整邮箱用英文逗号分隔。必须同时设置带时区的 `MOKI_APP_REVIEW_REGISTRATION_UNTIL`，到达截止时间即失效。清空列表并重启服务也可提前关闭。

未绑定的新子地址仍需先请求验证码，沿用冷却、过期、错误次数和单次消费限制。录屏时使用审核固定码进入注册流程，不投递邮件。验证和提交资料时再次核对授权、主账号和邮箱占用状态。已经注册的子地址只能使用邮件随机码登录。截止时间只影响新的验证和注册，不会删除已创建的账号或注销已有会话。

### Apple

用实际应用标识配置 `MOKI_APPLE_CLIENT_ID`，当前 Bundle ID 为 `com.moki.dinner`。另需 `MOKI_APPLE_TEAM_ID`、`MOKI_APPLE_KEY_ID`、`MOKI_APPLE_PRIVATE_KEY` 和 Fernet 格式的 `MOKI_APPLE_TOKEN_ENCRYPTION_KEY`。私钥和加密密钥只保存在服务端。

- `POST /api/v1/auth/apple/challenge` 获取五分钟内有效的一次性 nonce，通过桥接传给 Apple 系统授权请求。
- `POST /api/v1/auth/sessions/apple` 接收 nonce、identityToken、authorizationCode 和可选的 fullName。服务端校验 Apple 签名、签发者、受众、时效和 nonce，再校验授权码换回的身份。优先匹配 Apple 标识，其次使用已验证邮箱，私密转发邮箱不推断为真实邮箱。
- 删除 Apple 账号时先撤销刷新令牌，再删除本地账号。历史账号缺少刷新令牌时需重新授权。

### 分流与恢复

完整账号返回 token 和 user，直接进入首页。每个用户仅保留一个有效会话，服务端仅存会话令牌哈希。受保护接口返回 401 时清除会话。主动退出使用 `DELETE /api/v1/auth/sessions/current`。

新用户和未完成资料的用户收到 registrationToken、draftKey、expiresInSeconds 及可选的 suggestedName。注册凭证在 Redis 保留一小时，不可作为登录令牌。资料选项由公开的 `GET /api/v1/interests` 和 `GET /api/v1/profile-preferences` 提供。本机钥匙串保存一份独立草稿，有效期内回到上次步骤。凭证过期后需要重新验证相同身份。草稿保留七天，完成登录或注册后清除，不保存验证码或规则确认状态。

用户在社区规则页主动确认后，调用 `POST /api/v1/auth/registrations/complete`。请求包含 registrationToken 和 profile。后者沿用原资料字段 name、birth_date、interest_codes、meal_price_code、dietary_code、food_restriction_codes、food_restriction_notes、language_codes、social_code，并提交布尔值 `rulesAccepted=true` 和 `rulesVersion="2026-12-16"`。规则更新时同步修改 H5 版本和服务端校验值。旧版已登录但未填写完资料的用户通过 `PUT /api/v1/me/profile` 提交同样的资料和确认字段。

账号、身份、资料、偏好、确认记录、金币账户和会话在同一个数据库事务内保存。若最终响应丢失且凭证已被消费，重新验证身份即可登录。不要在日志中记录验证码、临时凭证、Apple 授权码或会话令牌。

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
