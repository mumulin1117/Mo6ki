# MoKi 项目规则

本文件适用于整个仓库。后续设计、实现、迁移、测试和代码审查必须遵守以下规则。

## 数据库关联规则

1. 所有外键只允许由依赖方（子表、明细表、业务表或关联表）单向指向被依赖方（主体表）。主体表不得为了反向访问而保存子表 ID、子表 ID 数组或重复的反向外键。
2. 用户是主体实体。用户相关业务表统一通过自身的 `user_id`（或语义更明确的 `author_id`、`sender_id`、`host_id` 等）引用 `users.id`；`users` 不保存 `profile_id`、`moment_ids`、`post_ids` 等反向关联字段。
3. 用户资料采用共享主键的一对一结构：`profiles.user_id` 同时作为主键和指向 `users.id` 的外键。禁止同时增加 `users.profile_id`。
4. 动态采用 `moments.user_id -> users.id`（如果实际表名为 `posts`，则使用 `posts.author_id -> users.id`）。用户资料采用 `profiles.user_id -> users.id`。数据库物理关系为 `moments/posts -> users <- profiles`；应用层可以把查询结果组织成 `Moment/Post -> User -> Profile`。
5. 一对多关系的外键放在“多”的一方；一对一关系使用依赖表的外键并增加 `PRIMARY KEY` 或 `UNIQUE` 约束；多对多关系必须使用中间关联表，禁止在任一主体表中保存对方 ID 数组。
6. 不得为了减少一次 JOIN 而复制用户名、头像或其他用户资料到动态等业务表。只有经过明确评审的历史快照、审计记录或不可变展示快照可以冗余，并须在字段和文档中标明其快照语义。
7. 所有外键必须定义合适的删除策略；所有用于反向查询或 JOIN 的外键列必须建立索引。删除策略应根据业务语义明确选择 `RESTRICT`、`CASCADE` 或 `SET NULL`，不得依赖隐含行为。
8. 查询用户的资料或业务数据时，通过依赖表的外键进行 JOIN 或反向查询，不得因此向 `users` 增加反向字段。例如动态作者资料使用 `moments.user_id = profiles.user_id`，需要用户核心字段时再 JOIN `users`。
9. 新增或修改数据模型时，如果需求与以上规则冲突，必须先停止实现、说明冲突并获得明确确认；不得自行引入双向字段、循环外键或重复关系来源。

## iOS MVVM 与响应式开发规则

1. 项目采用 UIKit、SnapKit、RxSwift 和 RxCocoa 实现响应式 MVVM。一个完整业务页面默认对应一个 `ViewController` 和一个 `ViewModel`；复杂且可独立复用的 Cell、Header、表单区块等组件可以拥有自己的 ViewModel。
2. 页面中具有业务意义、会影响展示结果的状态必须由 ViewModel 持有、计算并输出，包括但不限于加载状态、按钮可用状态、表单校验结果、错误信息、协议勾选状态、验证码倒计时和请求结果。ViewController 不得自行保存或推导这些业务状态。
3. ViewController 仅负责视图创建、SnapKit 布局、用户事件采集、输出绑定以及 UIKit 展示行为。ViewController 不得包含接口请求、数据持久化、表单校验、业务判断或业务数据转换逻辑。
4. ViewModel 采用明确的 `Input -> Output` 接口。用户输入和生命周期事件通过 `Input` 传入，页面状态和一次性事件通过 `Output` 输出。ViewController 不得绕过 Input 直接修改 ViewModel 内部状态。
5. 持续性的 UI 状态优先使用 `Driver` 输出，例如文本、按钮状态、加载状态和列表数据；一次性事件优先使用 `Signal` 输出，例如提示、错误、关闭页面和路由事件。UI 绑定必须在主线程执行，并保证不会因错误终止绑定流。
6. ViewModel 不得引用 `UIView`、`UIViewController`、`UIButton`、`UITextField` 等 UIKit 对象，也不得负责具体布局、动画或视图层级。ViewModel 必须能够脱离 ViewController 独立创建和测试。
7. Service、Repository、UseCase、Scheduler 等依赖必须通过构造器注入 ViewModel。禁止在 ViewModel 内部直接创建具体网络服务、数据库客户端或全局单例依赖，确有必要的系统级依赖除外且须封装协议。
8. 页面导航由 ViewModel 输出语义化 `Route`，再由 ViewController 或 Coordinator 执行 UIKit 跳转。ViewModel 不得直接执行 `push`、`present`、`dismiss` 等导航操作；ViewController 不得自行根据业务条件决定跳转目标。
9. 键盘显示、焦点、滚动位置、纯展示动画等不包含业务语义的瞬时 UIKit 状态可以由 ViewController 管理。若该状态会影响业务流程、需要跨页面保留或需要测试，则必须提升到 ViewModel。
10. ViewModel 内部状态不得由多个互不关联的可变来源共同维护。每项业务状态应有明确的单一事实来源，并通过 Rx 操作符派生其他输出，避免 ViewController 与 ViewModel 各自维护一份状态。
11. 新增或修改页面时必须同步检查 ViewModel 的输入、输出和状态归属；代码审查中发现业务逻辑或业务状态落入 ViewController，应视为架构问题并在合入前修正。

## iOS ViewController 基类规则

1. 所有业务页面必须继承泛型 `BaseViewController<ViewModel>`，由基类通过构造器持有该页面唯一且明确的 ViewModel，并统一提供 `DisposeBag`。
2. 基类统一定义并按顺序调用 `configureAppearance()`、`buildViewHierarchy()`、`makeConstraints()` 和 `bindViewModel()` 生命周期方法；子类通过重写这些方法完成页面配置，不得重复实现同类 `viewDidLoad` 模板代码。
3. 基类只允许提供跨业务页面通用的视图生命周期、Rx 资源释放、键盘处理、加载态和通用错误展示等能力。禁止在基类中加入任何具体业务状态、业务接口、业务判断或特定页面路由。
4. 只有当多个同类页面确实共享稳定的视图结构时，才允许在 `BaseViewController` 之上增加一层业务无关的专用基类，例如提供滚动容器和返回按钮的 `BaseAuthViewController<ViewModel>`。继承层级必须保持浅层，禁止持续叠加功能型父类。
5. ViewController 必须通过构造器接收 ViewModel；禁止在属性声明、`viewDidLoad` 或业务事件中临时创建 ViewModel。Storyboard/XIB 初始化默认禁用，除非需求明确要求使用。

## iOS UI 组件与布局规则

1. 页面或组件中存在明确的水平或垂直排列关系时，应优先使用 `UIStackView` 组织 arranged subviews，并通过 `axis`、`alignment`、`distribution`、`spacing` 和 `setCustomSpacing` 表达排列规则；外层定位、尺寸约束和无法由 StackView 表达的关系继续使用 SnapKit。
2. 不得为了形式统一而强行使用 `UIStackView`。重叠布局、自由定位、背景装饰、需要跨层级对齐或具有复杂约束关系的视图，应继续使用普通视图层级和 SnapKit。
3. 通用 UI 代码统一放在 `MoKi/UI` 下：页面基类放入 `UI/Base`，可复用控件放入 `UI/Components`，颜色、字体等视觉基础定义放入 `UI/Theme`。具体业务页面及其专属视图仍放在对应 `Features` 目录中。
4. 文件名和类型名必须表达具体职责，禁止新增 `ViewController.swift`、`CustomView.swift`、`Helper.swift` 等缺少业务或组件语义的泛化命名。文件名原则上与其主要类型名保持一致。
5. 仅供组件内部实现使用的属性、方法和嵌套类型应声明为 `private`。如果嵌套类型出现在组件构造器或其他调用方可见的 API 中，则它属于组件接口，不得声明为 `private`；应继续嵌套在所属组件内，避免污染模块级命名空间。
6. 页面、容器和组件的宽高默认必须由内容与约束关系自适应推导。禁止仅为方便布局而给容器添加固定宽高；应通过子视图到容器四边的完整约束链，让 Auto Layout 从内容反推出容器尺寸。
7. 使用普通视图和 SnapKit 实现自适应布局时，水平方向必须形成可求解的 leading/trailing 约束链，垂直方向必须形成可求解的 top/bottom 约束链。不得因为优先使用 StackView 的规则而改写用于验证普通约束自适应能力的临时示例。
8. 固定宽高只允许用于具有明确视觉或交互语义的叶子视图，例如图标、头像、插画比例、最小触控区域或设计明确要求的固定尺寸。文本、按钮、输入框、提示卡片和内容容器应优先依赖 intrinsic content size、内容边距、宽高比以及 `greaterThanOrEqualTo`、`lessThanOrEqualTo` 等约束适应内容变化。
9. 页面横向尺寸应相对 safe area、layout margins 或父容器的 leading/trailing 约束计算；禁止使用 `UIScreen` 宽高、机型判断或硬编码屏幕尺寸进行页面布局。需要限制大屏内容宽度时使用 `lessThanOrEqualTo` 和居中约束。
10. 文本视图不得依赖固定高度容纳文案。多行文本应配置正确的 `numberOfLines`，并通过上下约束、内容压缩阻力和 hugging priority 参与高度计算，确保文案变化、动态字体和本地化后仍能完整显示。
11. StackView 负责表达排列关系，自适应约束负责确定整体尺寸，两者必须同时满足。使用 StackView 时也不得给整个排列容器添加无业务依据的固定宽高；不使用 StackView 时必须手动建立完整且无歧义的双轴约束链。
12. 普通 `UIView` 本身没有 intrinsic content size。将普通 `UIView` 作为 StackView 的 arrangedSubview 时，必须通过其内部子视图建立完整且可求解的水平、垂直约束链，使 Auto Layout 能从内部内容计算该 item 在对应方向上的尺寸；不得依赖 StackView 猜测空容器的宽高。
13. 必须明确 StackView 交叉轴上的尺寸策略。使用默认 `.fill` 时，StackView 会约束 arrangedSubviews 填满交叉轴，item 内部不得再建立与该拉伸结果冲突的必需固定尺寸；若每个 item 需要保留由内部内容推导出的独立宽度或高度，应根据排列方向使用 `.leading`、`.center`、`.trailing`、`.top` 或 `.bottom` 等非 `.fill` 对齐方式。
14. StackView 自身未设置固定宽高时，其尺寸应由 arrangedSubviews 的可计算尺寸、间距和布局边距共同反推。使用非 `.fill` 对齐时，交叉轴尺寸由最宽或最高的 item 决定，其他 item 按 `alignment` 定位；使用 `.fill` 时，各 item 在交叉轴上的内部约束必须允许拉伸或压缩。
15. arrangedSubview 的内部自适应约束、StackView 的 `axis`、`alignment`、`distribution` 以及 hugging/compression resistance priority 必须作为一个整体设计。若出现同一方向既要求固定尺寸又要求填满不同尺寸容器的情况，应先澄清预期布局，不得通过降低任意约束优先级掩盖冲突。
16. ViewController、View 和可复用组件中的 UI 属性默认使用 `private let`，通过初始化闭包完成不依赖实例状态的外观配置。`let` 只禁止属性重新指向其他对象，不影响后续修改控件的文字、颜色、显隐、可用状态等 UI 属性。
17. 只有当 UI 组件的初始化必须访问 `self` 或其他实例成员、创建成本较高且可能不会被使用，或确实存在延迟创建需求时，才允许使用 `private lazy var`。禁止为了书写形式统一或减少初始化代码而将所有 UI 属性声明为 `lazy var`。
18. 按钮 target、手势回调、Rx 输入输出绑定等行为应优先放在 `buildViewHierarchy()` 或 `bindViewModel()` 等既有生命周期方法中，使 UI 属性可以保持为 `private let`。不得仅为了在属性初始化闭包中绑定行为而无必要地引入 `lazy var` 和对 `self` 的引用。
19. 只有组件引用本身确实需要在生命周期内被替换时才使用普通 `private var`。如果只是更新组件内部状态，仍应使用 `private let`，禁止通过重新创建并替换整个视图来完成普通状态更新。
20. 项目图片资源中的图标默认必须使用原始渲染模式（`UIImage.RenderingMode.alwaysOriginal`），保持资源自身颜色；只有设计明确要求跟随 `tintColor`、控件状态或主题动态着色时，才允许使用模板渲染，并应在代码中明确设置该行为。同一控件不同状态的图片资源即使原始画布尺寸不同，也必须在展示层归一到相同的显示尺寸，并保持一致的控件触控区域，禁止状态切换导致图标或布局跳变。
21. 项目内底部 Sheet 的顶部结构必须保持一致。默认以生日选择和城市选择 Sheet 为基准：使用页面内自绘的 `44×5`、圆角 `2.5` 的 grabber，距 Sheet 顶部 `12`；标题区距 grabber 底部 `12`，左右相对 safe area 缩进 `24`；标题字号 `28`、副标题字号 `17`、标题与副标题间距 `8`。使用该自绘 grabber 时必须关闭 `UISheetPresentationController.prefersGrabberVisible`，禁止同时显示系统 grabber，或为同类 Sheet 自行采用另一套顶部间距。
22. 可选择的胶囊标签必须明确表达选中状态。选中态除边框、背景或渐变变化外，文字尾部必须显示对勾图标；未选中态隐藏对勾。标签的宽度计算必须同时包含文字、图标、对勾和各自间距，禁止依赖裁切或重叠容纳选中态内容。
23. 具体兴趣标签必须在文字前展示兴趣图标。接口返回图标地址时必须使用接口图标，不得在客户端按兴趣 code 重复维护一套业务图标映射；“Any”等不对应具体兴趣数据的通用选项不显示前置图标，标签布局和宽度计算也不得为其保留图标占位。
24. 筛选项包含“自定义日期”“自定义价格范围”等二级输入时，二级控件必须作为所属 Section 的内容紧邻标签区域，并仅在对应自定义标签选中时展开；自定义值必须进入 ViewModel 的筛选状态并真正参与结果匹配，禁止只改变界面显隐。若结果数量需要在应用筛选并重新请求数据后才能确定，确认按钮必须使用“Apply filters”等固定动作文案，不得用当前缓存数据提前展示可能不准确的结果数量。
25. 设计稿明确规定日历的月份标题、翻月按钮、星期标题、禁用日期、今日状态、选中态或辅助文案时，不得直接使用无法完整定制的系统内联 `UIDatePicker` 代替。自定义日历必须使用真实日历计算月份首日、天数和星期偏移；过去日期不可选，今日与选中日期需要使用不同视觉状态，选中结果必须通过 ViewModel 输入参与业务筛选。
26. StackView 中按筛选选择条件展开或收起的日历、价格范围等二级内容必须提供一致的过渡动画，同时动画 `isHidden` 引起的布局变化以及 `alpha`、轻微位移和缩放；首次绑定初始状态不得播放入场动画。动画只负责 UIKit 展示，是否展开仍由 ViewModel 的业务状态决定，并必须支持 `.beginFromCurrentState` 与用户连续点击。
27. 双端范围选择不得通过两个相互覆盖的 `UISlider` 实现，因为端点靠近时上层控件会抢占另一个端点的触摸事件。必须由单一范围控件统一命中测试和跟踪手势，轨道、选中轨道和滑块外观等装饰子视图不得拦截该控件的触摸事件；端点相邻时按触点距离选择最近端点，距离相同时再根据首次移动方向决定端点，并始终保证最小值与最大值之间的业务步长。一次连续拖动期间必须锁定未操作端点，并忽略由同次 `valueChanged` 引起的外部状态回写，直到触摸结束，防止范围整体跳变。
28. 滑块等连续手势驱动的高频视觉反馈必须在当前跟踪事件中同步更新位置和轨道几何，不得仅依赖延迟到下一布局周期的 `setNeedsLayout()`；直接调整 `CAGradientLayer` 等装饰图层尺寸时必须禁用隐式动画，避免图层追赶手势造成丢帧或拖影。
29. 日历、范围选择器等可跨业务复用的复杂控件必须放在 `MoKi/UI/Components`，使用业务无关的类型名，并通过初始化参数或配置对象注入日期边界、数值边界、步长、单位及辅助文案。具体业务页面只负责传入配置并将组件事件绑定到 ViewModel，禁止在通用组件中持有筛选状态或写死某个业务场景的参数。
30. Discover 已应用的筛选必须由 Composition Root 注入的应用级筛选 Store 作为跨页面生命周期的单一事实来源，不得只保存在筛选 Sheet 或 ViewController。筛选结果、导航栏激活图标、再次打开 Sheet 的回显值以及筛选无结果空态必须由同一份已应用筛选派生；清除筛选时保留当前城市并同步重置 Store、列表结果和图标状态。
31. 计划详情状态必须同时考虑当前用户身份与计划生命周期。`plans.host_id -> users.id` 是 Host 身份的唯一事实来源，`plan_memberships` 只保存参与关系和参与状态，不得再重复保存 Host 角色。Host 在未完成计划中使用独立的管理型详情状态和页面，不得仅在成员详情页上替换按钮；普通成员继续按待组满、已确认、已签到和已完成状态展示。计划只有有效成员数精确达到创建时的 `capacity` 才进入 `confirmed`，不引入额外的最小成局人数。结束餐局按钮可对成员展示，但只有 Host 可以执行，其他成员点击时必须提示无权限。

## iOS 网络层规则

1. 网络层统一使用 Moya 和 RxMoya；业务代码不得直接使用 `URLSession` 拼装请求，也不得在 ViewController 中直接调用 Moya Provider。
2. API 按业务域定义独立的 `TargetType`，集中描述 `baseURL`、`path`、`method`、`task`、`headers` 和 sample data。禁止在 ViewModel 或 ViewController 中硬编码 URL、路径、HTTP 方法和请求参数编码。
3. `MoyaProvider` 必须由统一工厂创建，统一配置鉴权、日志、网络活动、Stub 和公共 Header 等插件；禁止业务模块自行创建配置不一致的 Provider 单例。
4. ViewModel 只能依赖 Repository、Service 或 UseCase 协议，不得直接依赖 `MoyaProvider`、`TargetType` 或 Moya `Response`。具体实现通过 RxMoya 发起请求并将响应转换为 DTO、领域模型或 `Void`。
5. Repository、Service、UseCase 和 Provider 必须通过构造器注入。禁止在 ViewController 或 ViewModel 中直接访问 `.shared` 网络客户端；应用级依赖由 Composition Root 或 Coordinator 统一组装。
6. 单次请求使用 `Single`，无返回值操作使用 `Completable`，只读持续数据流根据语义使用 `Observable`；不得为了方便而将所有接口统一包装成 `Observable`。
7. 网络层必须统一完成成功状态码校验、解码策略、服务端错误解析和底层错误映射。Moya `Response`、底层传输错误及服务端原始错误结构不得直接泄漏到 ViewController。
8. Token 的读取、保存和清理由独立协议抽象；鉴权 Header 应通过 Moya 插件或统一 Provider 配置注入，不得在每个 Target 或页面中重复拼接。
9. ViewModel 负责请求触发、加载状态、错误状态和结果状态，并通过 `Driver`/`Signal` 输出给 ViewController；ViewController 只能展示这些输出，不得自行订阅网络请求并改变业务状态。

## iOS 页面导航规则

1. 本项目仅支持 iPhone，不考虑 iPad、`UISplitViewController` 或多栏详情布局。项目使用 `AppNavigationController` 固化页面切换语义，禁止依赖 UIKit 容器对 `showDetailViewController` 的默认自适应行为。
2. 主流程页面前进统一使用 `show(_:sender:)`，返回统一使用 `popViewController(animated:)`，二者必须成对使用。除导航容器内部实现外，禁止直接调用 `pushViewController`。
3. 模态流程统一使用 `showDetailViewController(_:sender:)`，关闭统一使用 `dismiss(animated:)`，二者必须成对使用。`AppNavigationController` 必须把 `showDetailViewController` 明确实现为模态展示；除该容器内部实现和系统控制器的必要调用外，业务代码禁止直接调用 `present`。
4. 页面替换整个根流程时允许由 Coordinator 使用 `setViewControllers`，例如登录完成或退出登录；普通页面前进不得使用该方法模拟跳转。
5. 所有页面切换由 Coordinator 执行。ViewModel 只输出语义化 Route，ViewController 只把 Route 交给 Coordinator，不得直接执行 `show`、`showDetailViewController`、`pop` 或 `dismiss`。
6. Coordinator 必须明确区分栈内返回和模态关闭，不得通过 `presentingViewController`、导航栈数量等运行时状态猜测页面的进入方式。
7. 需要隐藏系统导航栏的 ViewController 必须遵循 `NavigationBarHidden` 标记协议，由 `AppNavigationController` 在页面即将显示时统一切换导航栏状态。页面及其基类禁止直接调用 `setNavigationBarHidden`，未遵循协议的页面默认显示导航栏。
8. 项目禁止实现自定义导航栏和自定义返回按钮。导航栏必须使用系统 `UINavigationBar`，标题和操作按钮必须使用 `navigationItem`/`UIBarButtonItem`，返回必须使用系统返回按钮及系统侧滑返回手势。
9. 导航栏及返回按钮不得加入 `UIScrollView`、列表 Header 或页面内容视图，不得随页面内容滚动。导航栏外观统一由 `AppNavigationController` 配置，页面只能配置自身的 `navigationItem`。
10. `standardAppearance`、`scrollEdgeAppearance` 和 `compactAppearance` 必须保持一致，禁止因页面上下滑动导致导航栏透明度、背景或按钮位置发生变化。确需隐藏导航栏时只能遵循 `NavigationBarHidden`，不得通过自定义导航区域模拟隐藏后的系统导航栏。

## Swift 闭包引用规则

1. 只有闭包内部需要引用 `self` 时才应用本节规则；未引用 `self` 的闭包不得为了形式统一而添加无意义的捕获列表。
2. 逃逸闭包、异步回调、网络回调、延迟任务、动画完成回调、Timer 回调以及 Rx 订阅闭包中直接引用 `self` 时，必须先使用 `[weak self]`，并在闭包首部使用 `guard let self = self else { return }`，随后只能通过已解包的 `self` 访问实例成员。
3. 禁止只写 `guard let self = self` 而不使用 `[weak self]`；这不会解除闭包对 `self` 的强引用。禁止在同一闭包中混用已解包的 `self` 和 `self?`。
4. RxSwift 优先使用 `drive(with:)`、`emit(with:)`、`bind(with:)` 和 `subscribe(with:)` 等不需要直接捕获 `self` 的 API。使用这些 API 时通过闭包参数访问 owner，不需要额外编写 `[weak self]`。
5. 同步、非逃逸闭包可以直接引用 `self`，不强制弱捕获；但如果闭包后来改为逃逸或被对象长期持有，必须同步改为 `[weak self]` 和 `guard let self = self else { return }`。
6. 默认禁止使用 `[unowned self]`。只有生命周期关系可以被严格证明且经过明确评审时才允许使用，否则一律使用弱引用保护。

## 项目验证规则

1. 完成代码新增、修改或迁移后，只允许执行编译检查，用于确认项目能够成功编译。
2. 除编译检查外，一律禁止执行其他验证或检查，包括但不限于单元测试、UI 测试、集成测试、快照测试、Lint、静态分析、格式化检查、代码覆盖率检查、启动或运行 App、模拟器或真机操作、界面截图及视觉对比。
3. 不得以「补充验证」、「保证质量」或「排查问题」为由自行执行上述禁止项。若后续确有需要，必须先获得用户对具体检查项的明确授权。
4. 经授权进行 UI 还原或截图对照时，须记录本次任务生成的临时图片路径。任务结束或中止时立即删除全部对照截图、缩略图、裁剪图及其缓存副本，包括仓库外临时目录和预览目录中的副本。保留项目原有图片、设计源文件和用户提供的素材。

