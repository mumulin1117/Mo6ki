# Mo6ki 未完成事项

本文档是 App、服务端和官网发布待办事项的单一记录位置。完成某项后，应在对应条目中标记完成并补充完成日期；不要把未完成事项重新分散到 README 或其他交付说明中。

最后更新：2026-11-09

## P0：发布前必须完成

- [ ] 接入正式邮箱验证码发送服务，替换当前只把验证码写入服务端日志的 `DevelopmentEmailCodeSender`，并配置发送域名、失败重试、限流和生产监控。
- [ ] 在 Apple Developer / App Store Connect 为正式 Bundle ID 启用 Sign in with Apple，并使用正式 Team 完成真机签名验证。客户端和服务端登录链路已经实现。
- [ ] 确认正式运营主体的完整法定名称，并更新 Privacy Policy 和 Terms of Use。
- [ ] 确认运营主体的注册地址或法律要求公开的联系地址。
- [ ] 确认产品最低使用年龄。当前 Privacy Policy 和 Terms of Use 暂按 **18 岁及以上**起草。
- [ ] 确认适用法律、争议管辖地及实际提供服务的 Mo6ki 法律实体。
- [ ] 由目标上线市场的合资格律师复核 Privacy Policy 和 Terms of Use。
- [ ] 核对生产环境实际使用的数据处理方和服务商，包括托管、数据库、对象存储、邮件、推送、地图/地点、客服、安全及支付服务，并按需要更新 Privacy Policy。
- [ ] 接入真实客服渠道；当前本地功能已明确调整为“Support notes”，不会再表现为已提交给客服。
- [ ] 配置 App 的生产发布环境：将 API Base URL 从 `127.0.0.1` 切换为正式 HTTPS 地址，按 Debug/Release 分离配置，替换 `com.demo.MoKi` Bundle ID，并完成正式签名、Team 和生产日志策略。

## P1：商店提交前完成

- [ ] 在 App Store Connect 创建 Consumable 商品 `coins_100`、`coins_300`、`coins_600`，填写价格与审核资料，并完成 Sandbox 交易配置。
- [ ] 将当前“收到订单字段即通过”的临时验单策略替换为 Apple 服务端正式票据验证，并补齐退款、撤销、异常订单监控和对账；当前接口已保存 App Receipt 与 Apple 交易号并保证交易号只能发货一次，但不能用于抵御伪造票据。
- [ ] 提供并配置正式 App Store 下载链接。
- [ ] 提供并配置正式 Google Play 下载链接。
- [ ] 为 Google Play 提供可公开访问的独立账号删除网页或等效的站外删除流程，并在 Play Console 中配置该 URL。
- [ ] 确认 App Store Connect 和 Google Play Console 中的隐私披露与 Privacy Policy、实际 SDK 和生产数据流一致。
- [ ] 确认虚拟金币、礼物、购买和退款描述与最终 StoreKit / Google Play Billing 实现一致。

## P1：App 核心体验

- [ ] 实现视频通话后再恢复好友页和聊天页入口；当前入口已移除。
- [ ] 完成餐局结束后的 Dinner planning 功能后再恢复入口；当前占位操作已移除。
- [ ] 完成餐局详情中的 Help 和 Dinner feedback 流程后再恢复入口；当前占位操作已移除。
- [ ] 接入 APNs 推送通知，并覆盖新聊天消息、好友申请、餐局邀请及餐局状态变化；同时补齐设备 Token 注册、注销、权限状态和通知点击路由。
- [ ] 建立 App 本地化方案，将当前硬编码英文文案迁移到 String Catalog，至少覆盖计划上线市场使用的语言，并验证动态文案、日期、时间、价格和服务端目录翻译的一致性。

## P1：安全与社区运营

- [ ] 完成正式 Community Guidelines 页面；当前官网入口仍为简要占位说明。
- [ ] 明确客服和安全团队的内部响应目标，但在具备稳定执行能力前不要在官网承诺具体 SLA。
- [ ] 确认举报、拉黑、内容审核和账号限制功能已连接生产服务，而不是仅展示原型交互。

## P2：官网上线配置

- [ ] 确认 Support 和账号删除页面的最终公开 URL。正式官网域名、Privacy 和 Terms URL 已确认。
- [ ] 将生产环境 App 内的支持入口指向最终 HTTPS URL；Privacy 和 Terms 已完成。
- [ ] 配置正式网站托管、HTTPS、缓存和错误页面。
- [ ] 确认 Google Fonts 的生产加载策略；如需避免第三方字体请求，应改为本地托管字体。
- [ ] 补充正式社交分享元数据、canonical URL 和搜索引擎收录策略。
- [ ] 在获得明确授权后再执行浏览器预览、截图、视觉对比或其他非编译验证。

## 已完成

- [x] 完善 App 内 Community Guidelines：补充尊重与同意、真实性、线下安全、内容与消息、隐私边界、金币礼物、举报拉黑、审核处罚及申诉规则；官网 Community Guidelines 页面仍作为独立待办。（2026-11-09）
- [x] 确认正式官网为 `https://www.mo6kiburst.site`，并将 App 欢迎页、账号同意页和设置页中的 Privacy、Terms 入口分别连接到正式 HTTPS 页面。（2026-11-09）
- [x] 完成统一会话治理：所有受保护接口的 401 会清除本地 Token 并返回登录流；主动退出始终完成本地清理；账号删除成功后清除 Token 和本地设置。（2026-11-09）
- [x] 完成 Sign in with Apple 删除撤销链路：客户端上传 authorization code，服务端换取并加密保存 refresh token，删除账号前调用 Apple revoke endpoint。（2026-11-09）
- [x] 建立举报审核、账号限制、封禁恢复、用户申诉及安全事件处理流程，包含管理员鉴权、状态流转、事件分级与账号动作审计记录。（2026-11-09）
- [x] 清理官网和不可达旧页面的过期 “coming soon / not available” 文案；Privacy、Terms 和 Support 官网入口改为真实页面链接，并删除废弃金币确认页面。（2026-11-09）
- [x] 确认官网统一联系邮箱为 `zhaotianlin19701021@icloud.com`，并用于客服、隐私请求、账号删除和安全举报入口。（2026-11-09）
- [x] 确认登录 Token 继续使用 `UserDefaults` 持久化，不再将迁移到 Keychain 作为发布待办。（2026-11-09）
- [x] 实现 Sign in with Apple：使用系统授权页获取 identity token，在客户端解析 JWT payload 的 `sub` 和邮箱（包括 Apple 私密转发邮箱），把 Apple 身份、邮箱与首次返回的姓名合并到用户账号和资料，并创建真实登录会话。（2026-11-06）
- [x] 实现 StoreKit 1 消耗型金币购买链路：加载 App Store 商品与本地化价格、监听交易队列、取得订单号/Apple 交易号/App Receipt、服务端幂等入账，并在确认发货后完成 Apple 交易。（2026-11-06）
- [x] 清理 App 内与实际能力不一致的原型、预览、样例和模拟成功文案；将 Prototype guide 改为真实的 About Mo6ki 页面，并修正设置、认证、安全、餐局和金币相关说明。（2026-11-06）
- [x] 收口尚未实现的交互入口：移除视频通话、餐后规划、Help 与 Feedback 的占位操作；Apple 登录和金币购买在真实链路完成后已经恢复。（2026-11-06）
- [x] 接通欢迎页协议链接和账号同意页 Terms、Privacy、Community Guidelines 文档入口。（2026-11-06）
- [x] 实现服务端账号删除及关联数据处理：撤销认证身份和会话、清除个人资料与社交关系、删除可移除业务数据、取消未完成的 Host 餐局，并匿名化必须保留的历史记录；App 已改为调用真实删除接口。（2026-11-06）
- [x] 将餐局举报接入服务端审核队列：保存餐局、举报人、分类、详情、审核状态和时间，App 餐局详情举报 Sheet 已改为提交真实接口并展示提交错误。（2026-11-06）
- [x] 创建英文和西班牙文 Privacy Policy 页面。（2026-11-06）
- [x] 创建英文和西班牙文 Terms of Use 页面。（2026-11-06）
- [x] 创建英文和西班牙文 Support 页面。（2026-11-06）
- [x] 将官网页脚的 Privacy、Terms 和 Support 占位入口替换为独立页面链接。（2026-11-06）
- [x] 为三个页面提供统一的响应式布局、语言切换和页面间导航。（2026-11-06）
