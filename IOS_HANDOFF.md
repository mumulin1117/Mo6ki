# Mivya iOS 工程

桌面名称和构建产物分别为 `Mivya` 和 `Mivya.app`。工程、Target 和共享方案仍使用 `MoKi`，沿用现有 CI 配置。Bundle ID 仍为 `com.moki.dinner`，保留原有签名、登录及内购关联。

## 拿到独立压缩包后

1. 解压整个文件夹，用 Xcode 打开其中的 `MoKi.xcodeproj`，选择共享方案 `MoKi`。
2. 选择已安装的 iPhone 模拟器，按 ⌘R。最低系统版本为 iOS 16.6，建议用 Xcode 26.6 或兼容版本。无需另装 CocoaPods、Node.js 或本地后端。
3. 真机运行需要在 Signing & Capabilities 中选择有权使用该 App ID 的开发团队，并提供包含所需能力的描述文件。压缩包不附签名私钥。

**Debug 和 Release 都连接正式服务。** 页面随 App 分发，登录、饭局、聊天、购买等业务功能仍需要网络，操作会影响线上数据。

## 在 Xcode 里找 H5

展开左侧的 MoKi 源码目录。下面两个文件必须来自同一次打包。

- `MuietCafeWorkCorner.png` 是 H5 资源。预览时看到灰色噪点属于正常情况，不能用图片编辑器缩放、调色或重新保存。
- `AllergySymbolKey.swift` 保存解密所需的两组材料。两组各有 64 个随机英文字母和数字。

独立工程已经包含这两个文件，编译时无需访问其他工程、打包脚本或 H5 源码。原生启动图继续显示到 H5 首屏就绪。加载失败时可以重试。

## 维护者更新 H5

维护仓库的 `iOS` 和 `MuietCafeWorkCorner` 是两个同级目录。前者是 iOS 工程，后者是可编辑的 H5 源码，请保留以便日后更新。

1. 在 `MuietCafeWorkCorner` 内修改页面。新脚本在 `index.html` 中使用 `<script defer src="文件名.js"></script>` 引入。设计图和字体放在 `assets/design`，在 `app.css` 中引用。
2. 打开 `iOS` 内的 `MoKi.xcodeproj`，使用共享方案 `MoKi` 编译。构建前的 “Sync H5 PNG” 会根据实际引用的页面内容和打包工具决定是否重新生成 PNG 和配套密钥。只改动未引用的文件不会改变页面。
3. 对外交付时双击仓库的 `scripts/导出iOS工程.command`。它会先同步资源，再在下载文件夹生成独立工程和同名 ZIP。只发送新 ZIP，已经发出的旧包不会远程更新。仓库根目录含有服务端配置和私钥，请勿整仓发送。

如需给另一位维护者提供可编辑的 H5，可在仓库根目录执行以下命令。目标目录必须尚不存在。

```sh
/usr/bin/python3 -B scripts/export_ios.py --editable "$HOME/Downloads/Mivya-Editable"
```

## 更新隐私政策与用户协议

登录页和设置页共用两份本地正文。修改隐私政策时编辑 `MuietCafeWorkCorner/privacy.html`，修改用户协议时编辑 `MuietCafeWorkCorner/terms.html`。每个文件按 `en`、`es`、`zh-Hans` 分为三个模板。保留模板 ID 与各节的 `policySection` 类名，目录会根据章节标题生成。

官网变更时，请同步更新三种语言的正文与日期，再重新编译并发布 App。网站更新不会修改已安装的版本。协议中的隐私政策链接使用 `#privacy`，联系邮箱由客户端固定指定。若邮箱地址变更，请同时修改两个模板文件和 `iOS/MoKi/HarborFrontBistro.swift` 中的收件人。

## 资源格式与加载

打包器按 2x、3x 分别合并入口 HTML、样式、脚本、字体和图片。每份页面先经过 LZFSE 和 zlib 两次压缩，再按顺序用 AES-GCM 和 ChaChaPoly 认证加密。两种倍率内容相同时只保存一份。PNG 每个灰度像素承载一个字节，开头依次为格式标记 MoKiH5v2、两段密文各自的四字节大端长度，之后是密文和行尾填充。

启动时 `ShortFictionAnthology.swift` 在后台读取灰度数据，按屏幕倍率取出对应内容，逆序解密、解压，在内存中补入语言设置后交给 WKWebView。页面清单和脚本执行顺序沿用维护工程的入口文件。

客户端离线加载需要持有解密材料。拿到工程或安装包的人仍有可能恢复页面内容。服务端密钥、数据库密码等机密请始终放在服务端。
