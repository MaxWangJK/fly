# Fly 苹果个人开发者注册与上架操作手册

核对日期为 2026 年 12 月 11 日。先完成个人会员注册。会员激活后再确认 Bundle ID、签名、测试与提审。无需注册公司即可申请个人会员。App Store 的开发商名称会显示你的法定姓名，商品页上的 App 名称可填写 Fly，实际能否使用以 App Store Connect 为准。[Apple 个人注册要求](https://developer.apple.com/cn/programs/enroll)

## 一、今天先完成个人注册

1. 准备本人 Apple 账户、双重认证、可接收验证码的受信任设备、本人法定姓名、邮箱、手机号、实际地址和有效身份证件。姓名应与证件和 Apple 账户一致，地址填写可核验的实际地址。个人注册无需提供公司的 D‑U‑N‑S 编号。
2. 中国大陆个人按 Apple 指引使用 **Apple Developer** App。在 iPhone、iPad 或符合官方条件的 Mac 上登录，进入「账户」，点击「立即注册」，选择「个人」，填写身份和联系资料。按 App 提示拍摄证件、进行身份验证并同意相关协议。身份验证资料直接交给 Apple。
3. 核对收款方和本地价格后购买年度会员。官方标价为每年 99 美元，按 Apple 在注册界面显示的本地价格和条款办理。保留确认邮件及收据。
4. 等 Apple 确认会员激活。随后登录 Developer Account 查看 Membership，记录 **Team ID**，登录 App Store Connect 核对账户角色及协议。只注册会员时，不需要先填写 Fly 的包名、SKU、商店截图或银行信息。

[Apple Developer App 个人注册流程](https://developer.apple.com/cn/help/account/membership/enrolling-in-the-app/) · [Apple 身份验证说明](https://developer.apple.com/cn/help/account/membership/identity-verification/) · [Developer Account](https://developer.apple.com/account/) · [App Store Connect](https://appstoreconnect.apple.com/)

## 二、Fly 的标识和字段

| 项目 | 目前已知或填写方式 |
| --- | --- |
| 产品名 | Fly。最终名称和本地化先在 App Store Connect 检查可用性。 |
| iOS 开发包 Bundle ID | `com.worldworkshop.fly`。这是本机 Xcode 签名配置和已校验开发包使用的值。 |
| Git 中的 iOS Runner Bundle ID | `com.flyproduct.fly`。干净检出与本机签名配置存在差异。 |
| macOS Bundle ID | `com.flyproduct.fly`，见 `macos/Runner/Configs/AppInfo.xcconfig`。 |
| 本机已有开发 Team ID | `536R3D5784`。仅用于识别当前签名配置。个人会员激活后，以自己账户显示的 Team ID 为准。 |
| 正式 iOS Bundle ID / 显式 App ID | 优先在新会员团队中检查 `com.worldworkshop.fly` 的归属和可用性。若已有正式记录，应继续在原团队发布，或按 Apple 支持的流程转让。只有确认此前无需要延续的记录且旧 ID 无法使用时，才在自己控制的命名空间注册新 ID。 |
| App Store Connect 的数字 Apple ID | 创建 App 记录后自动生成。与邮箱、Team ID 和包名用途各异。 |
| SKU | 若创建独立 iOS 记录，可用 `FLY-IOS-001` 作为内部编号。若确认做统一多平台记录，建议用 `FLY-001`。创建后需长期保存。 |
| 当前版本 | 源码为 `2.0.40+76`。已验证的 build 78 是开发签名测试包。正式上传的 build 以实际归档及 App Store Connect 已上传记录为准，选择新的构建号。 |
| 最低 iOS 版本 | 当前配置为 iOS 15.0。上传用 SDK 的最低要求和 App 支持的最低系统版本分别配置。 |
| 建议主分类 | 效率（Productivity），以实际上架功能及可选分类为准。 |

切换 Team 或 Bundle ID 可能影响升级识别、签名能力、本地数据容器及钥匙串访问。正式 ID 确定后，用隔离的旧版测试数据演练迁移。若希望 iOS 和 macOS 使用同一购买记录，需先核对两端是否能统一为同一 Bundle ID；当前两份本机安装包使用不同 ID。

[添加 App 和多平台记录](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/) · [App ID、Bundle ID 和合规字段](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/)

## 三、会员激活后准备 iOS 发布

1. **准备正式构建环境。** 当前 macOS 14.4.1 + Xcode 15.4 可用于此前的本地测试构建。Apple 当前的 iOS 上传表要求 Xcode 26 或更高，且使用符合要求的 iOS SDK。Xcode 26 的官方系统要求起于 macOS Sequoia 15.6。先查看 Mac 支持的系统与 Xcode 对照，升级符合条件的 Mac 或换用兼容构建机。升级之前即可完成个人会员注册。[上传构建要求](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) · [Xcode 系统要求](https://developer.apple.com/xcode/system-requirements/) · [后续变更生效日期](https://developer.apple.com/support/upcoming-requirements/)
2. **注册显式 App ID。** 在 Developer Account 的 Certificates, Identifiers & Profiles → Identifiers →「+」选择 App IDs → App，填写 Fly 描述和确认后的 Explicit Bundle ID。按正式功能启用相应能力。当前二维码、相册、局域网等提示已存在于 iOS 配置，仍应在归档和真机逐项核对实际触发与用途。
3. **创建商店记录。** 在 App Store Connect 的 Business 页面确认待签协议，再进入「App」→「+」→「新建 App」。选 iOS，填写 App 名称、主要语言、已注册 Bundle ID、SKU 和访问权限。
4. **归档并上传。** 在 Xcode 打开 `ios/Runner.xcworkspace`，选 Runner → Signing & Capabilities，选择自己的团队并核对所有发布配置的 Bundle ID。使用符合 Apple 要求的发布签名和 App Store Connect 分发方式。设置版本与递增构建号，执行 Product → Archive，使用 Organizer 的 Distribute App → App Store Connect 上传。也可用 Flutter 的 `flutter build ipa --release --build-name=<版本> --build-number=<构建号>` 生成归档后按官方流程上传。此前带开发设备列表和短期描述文件的 IPA 用于本地复测。
5. **先 TestFlight。** 等处理完成后先做内部测试，确认首次启动、离线使用、客户和订单、任务、文件导入、同步及权限。若邀请外部测试人员，按 App Store Connect 提示完成必要的 Beta 审核。用干净安装与升级数据分别测试，由测试人员使用合成资料。
6. **提交审核。** 在 App Store Connect 的版本页面选中已处理的正式构建，检查元数据、审核联系信息、出口合规和地区选择，点击「添加以供审核」，再进入待提交页面完成「提交以供审核」。可先选择手动发布，等审核通过后自行决定上线时间。

[准备应用分发](https://developer.apple.com/documentation/xcode/preparing-your-app-for-distribution) · [上传构建](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) · [提交流程](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/)

## 四、提审前逐项准备

| 资料 | Fly 的准备方式 |
| --- | --- |
| 商店商品页 | 准备名称、副标题、简介、关键词、主分类、版本更新说明、版权、公开支持 URL。参考简介可用「Fly 是一款管理客户、订单、任务与业务文件的工作台，支持在设备上管理资料，并可与已配对的电脑同步」。仅写正式构建实际提供的功能。 |
| 图标与截图 | 核对归档中的 App 图标和启动画面。用实际发布构建以及合成数据制作客户、订单、任务、文件和同步截图。按 Connect 显示的设备槽位与像素要求提供 1 至 10 张。支持 iPad 时检查 iPad 截图及对应功能。 |
| 隐私政策与标签 | 准备无需登录可访问的隐私政策 HTTPS URL，并在 App 内提供便捷入口。清点设备端保存、电脑配对/LAN 同步、第三方 SDK、可选服务、诊断和任何服务器实际接收的数据。政策说明用途、数据保留、撤回和删除渠道。根据最终包的数据流填写 App Privacy，核对第三方 SDK 隐私清单和 Required Reason API。 |
| 权限与审核路径 | 说明相机用于配对二维码或拍照，相册用于用户主动导入，本地网络用于连接已配对的电脑。提供审核联系人、邮箱和电话。若本地模式无需登录，写出从初次启动进入客户、订单、任务和文件的复查路径。需要账号或配对才能审核的功能，提供可用的审核环境、合成账号和操作步骤；视频可作为补充。若正式 App 允许创建账户，检查 App 内发起账户删除的要求。 |
| 评级、价格与地区 | 按正式内容完成年龄分级和内容权利问卷，填写价格及实际销售地区。涉及付费应用、内购或订阅时，先核对相应商业协议、税务和银行表单。需要在中国大陆提供时，在 App 信息查看 ICP 备案字段和实际地区合规要求；若包含受监管的出版内容，单独核对资质。 |
| 出口合规 | 核对 TLS、同步协议、第三方 SDK 及自有加密实现后据实回答加密问卷。若需要申报或文件，按 Connect 指引提交。 |
| 审核说明参考 | 「Fly 的基础客户、订单、任务和文件功能可在本地操作。可从底部标签进入对应页面。同步功能需要与同一网络中的 Fly 桌面端配对。审核用数据和同步环境说明以随版本提交的附件为准。」发布前按实际功能改写。 |

[截图规格](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) · [审核指南](https://developer.apple.com/app-store/review/guidelines/) · [隐私资料](https://developer.apple.com/app-store/app-privacy-details/) · [中国大陆可用性字段](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/) · [加密申报](https://developer.apple.com/help/app-store-connect/manage-app-information/determine-and-upload-app-encryption-documentation/)

## 五、macOS 发布需要另做什么

- **Mac App Store**：创建或扩展对应平台记录，配置该团队的 App Store 签名和分发，按当前上传矩阵核对 macOS 工具链。真实验证 App Sandbox 下的文件选择、数据目录、钥匙串、后台 Helper、联网与退出。Fly Service 和动态库要连同主应用一起签名。通过 Organizer 上传，填写 Mac 资料和截图后提审。
- **官网下载 DMG**：用 Developer ID Application 签名、启用 Hardened Runtime、提交 Apple 公证并附票据，核对 Gatekeeper。当前临时签名 DMG 用于本机测试。发布前在独立 Mac 上验证下载后的首次打开、导入、后台服务和升级。若提供 Intel，需同时构建和验证 Intel Helper。
- **知识库**：现有测试 DMG 关闭知识库。正式开放之前需核对私有构建配置、内容分发权和目标地区的要求。

[Apple 分发准备](https://developer.apple.com/documentation/xcode/preparing-your-app-for-distribution) · [Apple 公证指南](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## 六、自己填好的交接清单

- [ ] 个人会员已激活，记录自己的 Team ID 和续费日期。
- [ ] 已核对旧 App 记录与 Bundle ID 的归属，记录正式 iOS 和 macOS ID。
- [ ] 已记录 App Store Connect 数字 Apple ID、SKU、发行版本和构建号。
- [ ] 已提供支持 URL、隐私政策 URL、审核联系人及可审核的演示路径。
- [ ] 已确认发行国家或地区、价格、加密申报及所需备案。
- [ ] 已验证正式签名、真机安装、升级和 TestFlight，再提交审核。

身份证件、账户验证码、证书私钥、`.p12` 密码、App Store Connect API 私钥和真实客户数据保存在自己的安全位置。这个 Git 文档只记录公开字段和操作步骤。

## 七、代码审查与提审关卡

- **隐私与支持（5.1.1）**。iOS/iPadOS 的「我的」提供离线可读的隐私政策。网页稿为 `web/public/fly-ios-privacy.txt`，与 App 内使用同一份文本。签发前核准政策正文和 App Support 联系方式，将该文本发布在可免登录访问的 HTTPS 地址；公开 URL 验证后用 `--dart-define=FLY_IOS_PRIVACY_POLICY_URL=https://…` 写入正式构建，并在 App Store Connect 填同一个隐私 URL。当前未验证公开部署，App 内在线入口在配置真实 HTTPS URL 后才显示。
- **权限和通讯**。iOS ATS 从全局豁免改为仅允许本地网络例外。现有电脑配对依赖 LAN 发现和 HTTP 地址。用真机复测扫码、局域网搜索、拒绝后恢复权限、首次连接和文件同步。ATS 配置本身不会给局域网协议加密；仍需记录实际链路、认证、凭据保存和传输保护情况。摄像头、相册和本地网络用途说明已随 iOS 配置提供。Mac 桌面有另外的自定义服务地址路径，此轮只更改 iOS 配置。
- **隐私清单及第三方依赖**。Runner 声明文件时间戳类别，理由为应用容器和用户明确授权的文件，用于管理副本及导入。正式归档后使用 Xcode 的隐私报告检查聚合后的 API 原因、SDK 清单和签名，并核对实际数据流与 App Privacy 问卷。现有公开 App 页面、检测更新、文件分享等网络路径需要按最终构建审计，不能仅凭未启用匿名统计推断 App Privacy 可选择「未收集数据」。
- **登录、支付与审核环境**。手机的基础功能走本地账户，当前界面未找到旧云账号注册表单的入口。正式包若启用云账号注册，要完整走通 App 内删除账号。若添加付费数字功能或订阅，还需按目标地区规则检查购买路径与恢复购买，并重新填写隐私资料。审核备注应说明本地使用和可复查的同步环境。
- **最终构建和设备复测**。现有 Xcode 15.4 只能做本机编译检查，不能替代符合上传要求的正式归档。正式归档前核对 Bundle ID 所属团队、隐私和支持 URL、审核演示资料、年龄分级、App Privacy、地区备案与出口合规。使用真机复测首次安装、离线、导入、配对与升级，再走 TestFlight 和审核。

[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [ATS 本地网络例外](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking) · [Required Reason API](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons) · [第三方 SDK 规则](https://developer.apple.com/support/third-party-SDK-requirements/)
