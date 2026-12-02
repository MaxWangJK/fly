# Chrome Stage 6E 交付报告

本报告以最终源码、测试及工件证据为准。交付源码检查点 `5df591e`（应用业务源码与完整回归基准`610c9ed`一致，后续只改升级保护/验证工具/文档）；基准 `8bec5e5` / `chrome6e-baseline-20261201`。不推送、发布、部署或进入 Stage7。官网及独立书稿不纳入本轮提交。

## 实际实现

- [x] 组件能力发现、旧Host诊断、有限连接退避、脱敏网页结构诊断；聊天弱标题与正式来源身份分离。
- [x] Desktop明确启用的Trusted Client：固定Host摘要、签名Chrome父进程、OS Vault策略、固定扩展ID、逐请求HMAC/nonce与细粒度scope复验。撤销/禁用不会自动恢复。
- [x] V1/V2权限预设冻结；V3新增订单写入及独立财务读取，必须明确启用或迁移。业务授权不替代Provider出站及费用确认。
- [x] 紧凑Copilot、网站与技术配置收纳、逐站助手偏好、手势打开Side Panel、显式启动偏好及可选静态New Tab构建。
- [x] Workspace布局/网站偏好、客户和任务查询/详情/受控预览确认写入、订单PI搜索/状态筛选/详情/新建/状态及交期更新。使用原Service/executor/Repository和原财务公式，不创建第二套业务库。
- [x] 按用户2026-12-02最新指令暂停插件文件库/浏览器文件预载。WhatsApp输入区附近独立按钮、Copilot和Workspace文件入口唤起已登记的Desktop；浏览器不加载文件索引和文件正文。
- [x] Windows同一安装窗口复用、紧凑临时置顶、按鼠标所在屏幕与DPI限界、退出恢复原窗口。复用原生系统文件拖出，用户自行核对并发送；不修改网站发送逻辑。
- [x] 原生窗口独立Profile验证通过：消息转发复用/重复打开/临时置顶/普通窗口及最大化恢复/原路由保留；DPI96，内存库，无框架错误。
- [ ] 真实WhatsApp拖放、真实平台DOM及用户原有Profile仍待用户测试。

## 技术与文件

主要代码：`lib/core/local_service/browser_bridge.dart`、`browser_workspace_business.dart`、`browser_workspace_preferences.dart`、`browser_desktop_launcher.dart`、`native_host_identity.dart`、`business_service.dart`、`bin/fly_chrome_host.dart`；`lib/app/app.dart`、桌面文件浮窗及`windows/runner`；扩展`background.js`、`platform-runtime.js`、`browser-behavior.js`、`desktop-files.js`、`workspace.js`和Copilot。

升级/构建入口位于`scripts/upgrade_chrome_components.ps1`、`Upgrade-Fly-Browser.cmd`、`build_chrome_6e_windows.ps1`及`build_chrome_6e_extension.ps1`。升级脚本核验完整包、稳定安装目录与固定身份；不自动修改用户原Profile或凭据。

Schema **26**、Native Protocol **1**不变；无数据库迁移。偏好复用原app_settings，写入复用原业务命令回执。凭据/信任策略在OS Vault；新增普通日志不含客户正文、Key或桌面token。

版本：Desktop **2.0.37+73** / Extension **0.5.1** / Service **1.8.0** / Native Host **1.1.0** / Trusted preset **3**。扩展固定ID `aedkbfkpaakddjnknbdaehlnlcbfkeia`；正式Host名`com.flyproduct.workspace.dev`。

## 测试与证据等级

- [x] 模块检查点：M2联合15项；M5C订单/授权联合18项；M6相关14项及浮窗Widget；Node最终38项通过。每个检查点均有单独复验，不能把它们拼作一次全量通过。
- [x] 隔离Chrome合成页面：Copilot三组21截图、Workspace三组18截图、WhatsApp按钮两种宽度及撤权/移除；不代表真实账号或DOM支持验收。
- [x] 实际隔离Chrome126 + AOT Native Host + 正式Service：自动信任连接、无手动配对、真实UI任务预览确认后数据库落库、同一隔离Profile重开后重连。随机临时Host注册已清理，原用户注册/Profile未修改。见`verification/chrome6e_native_browser.json`。
- [x] 上述实际链路发现并修复PowerShell子进程继承不兼容模块路径导致身份检查失败；显式系统模块及子进程环境修正，不放宽Chrome签名/父进程校验。失败检查有限间隔重验，不后台循环。
- [x] 原生文件窗口实测见verification/chrome6e_palette_native.json。首两轮测试误取同进程辅助窗口导致恢复比较失败；改为按PID和主窗口类精确枚举后通过，生产恢复代码未改。失败证据attempt1/attempt2保留；不是首轮通过，也不证明真实平台附件投递。
- [x] 最终应用源码610c9ed完整Flutter回归 **913通过 / 3环境依赖跳过 / 0失败**，21分07秒，单次完整运行。Node最终38通过。其后仅修改测试工具、升级脚本和文档，应用lib/bin/windows/扩展源码保持不变。
- [x] 最终全项目analyze零问题，27.3秒；早一轮新增测试工具的一处if花括号提示已修正。应用源码未因此变化。
- [x] 最终Windows Release构建160.6秒；完整455文件与455个ZIP条目逐项SHA256核验，配套Native资产和源码扩展41文件匹配。标准/可选NewTab独立扩展各41文件及ZIP核验，固定ID保持。
- [x] 最终包内Service/Host再次通过真实隔离Chrome/Native任务落库与重开连接；测试哈希与包内完全一致。隔离最终包升级、重复升级保留回退、回退及损坏拒绝通过；随机注册已清理，原注册路径/Host哈希与M0基准一致。
- [ ] 命令行临时加载隔离扩展未观察到runtime.onStartup事件；启动自动打开及会话恢复仍未实机验收。去重使用runtime.getContexts，不额外索取tabs权限。
- [ ] 原用户Profile、真实WhatsApp/Messenger/Facebook/Business Inbox、收费Provider、macOS、干净Win10安装、其他DPI/多屏及真实OLE附件投递未验。收费调用 **0**。

## 32项交付答复

1. 网站授权仅允许扩展运行，不等于已取得可靠会话锚点/正式业务身份。用户脱敏诊断中header/message/editor存在，但conversationAnchor缺失，不能以标题替代身份绑定。
2. 实际确认旧注册及运行Host来自`build/chrome-m1`，ping缺少新文件/工具能力；Desktop/Service来自原Windows-Dev。另在隔离真实Chrome中确认PowerShell模块继承问题导致可信父进程检查失败，已修复。未读取真实DOM，不能声称确认其具体选择器根因。
3. 新适配支持有界语义标题候选；真实聊天标题是否恢复仍待用户验收。
4. 新适配支持无可靠身份时临时只读预览；保存、绑定、AI及Memory仍需可靠身份。真实消息预览待用户验收。
5. 原Host能力确实过旧；不是简单重复授权网站能解决的问题。
6. 原用户环境为6D Desktop/Service，Host为旧M1。最终交付版本见上；未静默替换原运行进程/注册。
7. 文件路线已按最新指令替换成Desktop入口，不再建设插件文件库或预加载文件数据。原Service兼容接口保留。
8. 已实现，并在隔离真实Chrome/Native/Service验证自动连接。
9. 正确安装配套Host并在Desktop显式启用后无需日常配对；撤销/关闭或旧组件应由用户修复，不能自动绕过。
10. 固定安装、Host哈希、签名Chrome父进程、固定扩展/用户/workspace、OS Vault及逐请求权限共同限制。无SQL、Shell、任意路径、Key、desktop token和家庭财务权限；同OS账号已被控制不在防御能力内。
11. 四种支持平台可按HTTPS域名及Business Inbox路径识别，真实账号兼容仍未验。
12. 已收纳到设置和按需网站提示，Provider授权独立。
13. 已紧凑化；真实隔离Chrome渲染验证，不等于真实账号验收。
14. 客户、任务、订单支持原Service实际业务读写，写入先预览确认/版本校验/事务/幂等；财务只读投影。低频Desktop功能与丰富备注/渠道不宣称全部复制。
15. 已实现默认关闭、用户明确开启的启动偏好与去重；实际onStartup/会话恢复未验收。
16. 默认包不接管New Tab；可选独立静态manifest override变体，二选一加载，同一扩展ID，不能通过普通运行时开关假装切换。
17. Chrome要求用户手势调用sidePanel.open；逐tab配置可用性不等于无手势强制展开。
18. 非支持页面禁用对应tab助手；已打开的浏览器原生Side Panel关闭行为受Chrome控制，不承诺强制隐藏整个浏览器侧栏。
19. 原20MiB加密通道约28.5秒；暂停的实验回环二进制约1.899秒、256MiB约19.747秒。这是已撤下实验，**不是最终交付吞吐**。最终路线不搬运文件到浏览器，直接系统拖放，真实平台拖放耗时未测。
20. 本阶段真实模型调用0，未验证新模型质量或计费。
21. 四平台结构适配与合成夹具通过；真实平台支持等级维持“待用户验收”，不是全平台已验证。
22. 草稿可复制；附件通过Desktop手动拖放，用户发送；未实测的编辑器/附件自动注入保持关闭。
23. 最终Flutter全量913通过/3跳过/零失败（21分07秒）；Node38通过。原始完整日志摘要见verification/chrome6e_tests.json，不以历史全量或专项替代。
24. 专项及实际Native证据见上及`docs/verification/chrome6e_*`；失败和修正历史保留。
25. Schema26，无迁移。
26. Desktop2.0.37+73 / Extension0.5.1 / Service1.8.0 / Host1.1.0 / preset3。
27. 完整Windows目录`build/chrome-6e/Windows-Dev`，ZIP `build/chrome-6e/Fly-Chrome-6E-Windows-x64-2.0.37-build73.zip`，最终构建成功后才是交付工件。
28. `build/chrome-6e/extension-standard-0.5.1`及`Fly-Chrome-Extension-0.5.1-standard.zip`；可选`extension-newtab-0.5.1`及对应ZIP，最终构建结果另记。
29. 按`chrome/UPGRADE_AND_RECOVERY.md`：保存并退出旧Desktop/Service，完整解压，用户关闭Chrome后使用统一升级入口，打开新Desktop并明确验证配套组件/权限迁移，加载同ID扩展，逐站授权。不删除原数据/Profile。
30. 未验证清单见上；原生窗口已单独实测，真实平台投递不以Widget/fixture结果冒充。复杂客户资料、任务高级过滤等后续能力仍由Desktop完成，不声称浏览器完整复制Desktop。
31. 无Schema变化；停用/退出新版后恢复完整旧Desktop/Service/Host与旧扩展，升级工具可回滚注册；保留同一业务数据和原备份，不只回滚EXE，不删Vault或Profile。
32. 交付源码检查点`5df591e`，应用业务完整回归基准`610c9ed`；最终文档/证据提交与本地标签见最终验收，不推送。

## 安装与用户测试

请整体解压Windows包；不能仅复制fly.exe。按`chrome/UPGRADE_AND_RECOVERY.md`操作，先检查实际组件版本。网站助手允许后，在WhatsApp输入区附近点击“Fly文件库”；Fly紧凑窗口暂时置顶。将真实文件从Fly拖入聊天输入区，核对平台附件预览后手动发送；返回/关闭浮窗恢复原Fly页面。窗口定位靠鼠标和工作区，不能理解网页输入框的原生屏幕坐标，也不承诺每种缩放下恰好贴边。

现有用户的正式后台、注册、原Profile和OS凭据没有被测试脚本更改。隔离实际测试使用单独数据目录、随机临时Host名和合成客户/任务；没有用户业务数据上传。所有新增能力复用原依赖，未引入新的第三方运行时库；原生组件及许可证随完整包核验。

## 最终工件与资源记录（2026-12-02）

- [x] Windows完整目录：`build/chrome-6e/Windows-Dev`。整体解压后运行`fly.exe`，包含Service/Host/SQLite/Flutter资产、许可证和统一升级入口，不是可单独复制的EXE。
- [x] Windows ZIP：`build/chrome-6e/Fly-Chrome-6E-Windows-x64-2.0.37-build73.zip`，35,835,132字节，SHA256 `11E4D33FF6F07F05A72BD91B656687CFBA0A384D03C9900682D368681CAE1059`。
- [x] 标准扩展：`build/chrome-6e/extension-standard-0.5.1`及`Fly-Chrome-Extension-0.5.1-standard.zip`，SHA256 `7ECD9B5025414F287A1B042A9282875F841BA9D062F067509C2E45A12320775D`。
- [x] 可选NewTab扩展：`build/chrome-6e/extension-newtab-0.5.1`及`Fly-Chrome-Extension-0.5.1-newtab.zip`，SHA256 `F775FE8070612404F65628B7B493A80EE02FF8205FEE5A800578116DC2D98DD8`。两种变体二选一，不并装、不默认接管。
- [x] 机器证据：`verification/chrome6e_builds.json`、`chrome6e_extensions.json`、`chrome6e_package_verification.json`、`chrome6e_tests.json`、`chrome6e_native_browser.json`、`chrome6e_palette_native.json`、`chrome6e_upgrade.json`。
- [x] 最终AOT Service合成隔离目录首次启动并连接2,682毫秒；Chrome关闭后的8,366毫秒空闲采样，Service累计CPU增量0.0秒、工作集29,007,872字节（约27.7MiB）、私有内存23,646,208字节。短采样不是长期/生产负载或完整Desktop/Chrome资源测量，不能推导一直零CPU。
- [x] 代码检查点`5df591e`；本地最终文档及证据标签`chrome6e-verified-20261202`。最终业务应用源码相对完整回归基准`610c9ed`无变化。仅本地提交，无推送/发布/部署，停止在6E。
- [ ] 原用户Profile/真实平台DOM及附件拖放、onStartup/会话恢复、其他DPI/多屏、macOS与干净Win10安装继续未验证。后续丰富客户备注/渠道、任务高级过滤/日历矩阵等仍由Desktop完成；本阶段不擅自进入Stage7。
