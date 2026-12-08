## 2026-12-08 补充：导航与 Apple 迁移

本轮导航拖动、客户当日改期保留、手机无 AI，交付版本 2.0.40+76。Schema28/Service1.10.0 不变；详见 docs/NAVIGATION_MOBILE_20261208_REPORT.md。迁往 MacBook 的必需文件和真实业务数据迁移边界见 docs/MACBOOK_TRANSFER_AND_BUILD.md。Windows 源码目录不等于 E:/workSpace/fly2.1 正式数据根。Apple 平台尚未实机构建/签名验收，不得据 Windows 结果勾选完成。

- [x] 本轮最终交付：Desktop2.0.39+75 / Service1.10.0 / Extension0.7.0 / Schema28，457文件Windows安装EXE和44文件独立插件ZIP均核验；最终analyze零问题，Node45，相关76+收尾28+历史7（77不同用例闭环，非一次77全绿），30张隔离UI，AOT Service/Host实测通过。见chrome/COPILOT_COMPLETE_REPORT.md（根目录文档通过docs/进入）。

## Copilot 联系人与工作工具（2026-12-07）

- [x] 公开手机号精确CRM匹配、重复保护，Meta thread/profile分型隐藏映射。
- [x] 未入CRM会话本地持久化、明确新增CRM后保留聊天/背景/分析历史；Schema28升级及失败恢复测试。
- [x] 短语层级CRUD/移动、空目录保护、四预设跟进任务、提示词偏好/历史/版本冲突。
- [x] 当月跨任务已知Token/费用分币种/未知计数/本机复用统计；同会话分析逐字段/单条分页比较。
- [x] JSON Body user_id匿名本机用户哈希；三个真实模型任务各有成功，5次总调用含2次失败，未自动重试。
- [ ] 真实平台多版本DOM与本人账户可靠识别验收、跨浏览器账户归并；无稳定公开身份时保留手动降级。
- [ ] 旧总需求的独立Snapshot重建、多产品机会、远程适配JSON、80原创策略和桌面管理仍未在本轮完成。

详细结果：chrome/COPILOT_COMPLETE_REPORT.md；安装测试：chrome/COPILOT_COMPLETE_TESTING.md。

## Copilot V2 首模块（2026-12-07）

- [x] 整理5158行插件材料为统一开发提示词：docs/chrome/COPILOT_V2_IMPLEMENTATION_PROMPT.md（docs内引用去掉docs前缀）。
- [x] Service1.9.0/Extension0.6.0/Schema27：四任务、结构化双语输出、背景/权限、有界上下文、Job认知复用及缓存；新开发目录extensions/fly-copilot保留原目录变动。
- [x] 最终35项相关Flutter、42项Node、analyze零问题；3组24张隔离UI、独立Service/Host及458文件Windows开发目录核验。见ai-intelligence-v2-test-report.md及ai-intelligence-v2-release-notes.md，根目录文档从docs/查阅。
- [ ] 自动身份/未入CRM会话、完整Snapshot、多产品机会、远程JSON、短语层级/跟进、80原创策略与桌面管理、最终安装包及真实平台/模型验收。不是整个任务书完成；后续按ai-intelligence-v2-development-plan.md继续。

## 最新安装包交付（2026-12-07）

- Desktop/Android2.0.38+74、Service1.8.2/Schema27已完成Windows安装EXE及原签名APK构建，456文件载荷、签名/版本/CRC核验通过，最终analyze零问题。
- Native Host增加Schema26/27兼容，实际隔离Host/Service/SQLite100条聊天、回执与撤权验证通过；未操作真实浏览器/生产后台/注册。
- 安装前保存并在设置停止旧后台；旧库升级前一致快照，新27库不可被旧程序盲开。干净Win10/Android及Apple真机未验，不自动安装或推送。详情见docs/CRM_ORDER_RELEASE_20261207_REPORT.md；下方未打包描述是此前源码验收阶段的历史状态。

## 最新客户/订单修订（2026-12-07）

本轮按用户要求精简客户优先级/侧栏、修复等级高亮、跟进日期红色单行、成功反馈居中、完成后选中今日下一条；订单按状态导航、双击改状态，增加按月利润确认及首页统计。Schema27 / Service1.8.2必须配套，旧26库升级前由DatabaseSafety快照保护，不可用旧程序盲开新库。现有生产后台未操作；本轮源码/测试与未验证/打包状态见docs/CRM_ORDER_20261207_REPORT.md。上一轮安装包仍是旧26/1.8.1版本。

# Fly：新电脑 / 新对话接续入口

## 最新工作流修订（2026-12-06）

本轮在42c5a46后按用户要求实现客户五页签、订单三页签、任务一体编辑、客户/订单文件归类、单行表头与后台逐文件自动备份。Schema26不变；Service1.8.1新增backup.background.v1，测试时必须与新版Desktop配套，不能仅换桌面EXE沿用1.8.0后台。未操作真实后台或注册，未改官网/书稿/扩展预先调整。

本地标签ui-workflow-verified-20261206；完整457文件测试ZIP为build/ui-workflow-20261206/Fly-Windows-Workflow-20261206.zip，配套后台1.8.1已经独立隔离进程测试。最新证据及恢复边界见docs/UI_WORKFLOW_20261206_REPORT.md。客户文件是保留旧附件归属的逻辑归类，不是重复复制；自动备份先一致数据库快照，再逐文件校验，失败不推进成功日期。手机布局合成测试不等于真机验收。

## 全面 UI 改造（2026-12-06）

用户不满意旧视觉，授权结合四份外部建议全面重做表现层。已接入灰白/青绿及蓝灰深色体系、记录头像与状态层级、统一分类、客户/订单详情分区、草稿保留、宽财务视图、手机导航、任务属性及表单关闭保护。保留表头、右下新增、既有隐藏偏好与全部业务逻辑，未改Schema26 / Service1.8.0，未开始新业务阶段。

基准 c87ed41；本轮详细实现、真实验证与回滚说明见 `docs/UI_REDESIGN_20261206_REPORT.md`，离线截图入口为 `docs/ui/REDESIGN_PREVIEW.html`。不要把旧全量验收或合成截图当成本轮真机验收；官网、书稿、扩展目录的预先调整与本轮无关，应保留。

本轮本地标签`ui-redesign-verified-20261206`。92个相关用例闭环、20组布局、4组102张合成截图、最终analyze零问题；完整457文件Windows预览ZIP逐条核验，位于`build/ui-redesign-20261206/Fly-Windows-UI-20261206.zip`。测试失败与复验过程、包哈希和未验证事项按本轮报告记录，不称单次全仓全绿。此轮未打包APK，不自动安装或推送。

## 当前 UI 预览（2026-12-05）

已完成用户追加的桌面界面精修：同色Windows标题栏、首页悬停修复、精简导航、业务列表/详情统一、语义配色、临时微玻璃浮层及成功反馈。沿用2.0.37+73 / Service1.8.0 / Schema26，未进入Stage7，无收费调用，不自动安装、注册或推送。

完整包 `build/ui-polish-20261205/Fly-Windows-UI-20261205.zip`（457文件）；整体解压后使用配套组件，不能仅带EXE。源码、回滚、45项相关回归/20组布局/4组渲染/3项启动与备份、原生窗口证据及限制见 `docs/UI_POLISH_20261205_REPORT.md`。84张隔离演示截图在 `docs/ui/screenshots/polish-20261205/`。原扩展目录调整、官网、书稿、用户后台/Profile/注册保持不动；以下6E仍为此前稳定全量基准，不应当作本轮全仓全量回归结果。

## 当前交付：Chrome 6E（2026-12-02）

6E交付代码5df591e，业务应用与完整回归基准610c9ed一致。插件文件库和浏览器内存传输按用户要求暂停，改为网页“Fly文件库”按钮唤起原桌面文件模块；原生拖拽、临时紧凑置顶及恢复复用旧业务。组件Desktop2.0.37+73 / Extension0.5.1 / Service1.8.0 / Host1.1.0 / Schema26 / Protocol1。最终Windows包、标准/可选NewTab扩展、测试及哈希见docs/P1_STAGE_06E_REPORT.md与verification/chrome6e_*。

单次最终全量913通过/3环境跳过/零失败，analyze零问题，Node38通过；原生窗口正常/最大化恢复、最终组件实际隔离Chrome自动连接/任务落库/重开连接、隔离升级/重复升级/回退/损坏拒绝通过。完整455文件Windows ZIP及两种各41文件扩展核验；标签chrome6e-verified-20261202。本阶段停止，未推送/发布/部署。

Windows：build/chrome-6e/Fly-Chrome-6E-Windows-x64-2.0.37-build73.zip；标准扩展build/chrome-6e/Fly-Chrome-Extension-0.5.1-standard.zip。整体解压并使用配套组件，不能只复制fly.exe。真实平台DOM/附件拖放、onStartup/会话恢复、其他DPI/多屏、macOS及干净Win10仍待验收。

原用户Chrome/WhatsApp/Profile操作仍暂停；隔离真实Chrome/AOT Native/Service自动连接、任务实际落库和重开连接通过，不能冒称真实平台DOM/附件验收。不推送、不部署、不进入Stage7。完整任务与未完成项见docs/DEVELOPMENT_TASKS.md。旧传输实验数据仅是暂停方案测量，不代表最终源码吞吐。

已有用户需整体使用新包，保存并主动停止旧后台，按docs/chrome/UPGRADE_AND_RECOVERY.md使用统一升级入口及Desktop明确验证/迁移。不能只换插件/EXE，也不能静默恢复已撤销权限。原用户后台、注册、Profile、凭据、官网和书稿保持不动。以下6D及更早的停止边界是历史，不覆盖当前6E授权。

## 当前交付：Chrome 6D（2026-12-01）

用户要求完成6D本地开发交其测试，暂停真实WhatsApp读取和Chrome操作；不推送/部署、不进入6E。基准bb5b278及chrome6d-baseline-20261201；最终生产源码005debc，Desktop2.0.36+72 / Extension0.4.0 / Service1.7.0，Schema26/Protocol1/固定ID及原配对不变。

已实现逐站可选权限、ISOLATED双握手/精确窗口与页面、脱敏诊断、四平台候选和人工身份/导入、独立原始消息/检查点及共享已确认客户记忆、截图裁剪后本机导入。同名会话缺可靠锚点降级手动；来源换绑使派生记忆失效；文件按有效推进续期并设硬上限。真实平台未验，草稿/附件注入关闭；文件吞吐优化延后6E，不冒称速度提高。

全量890通过/3依赖跳过/3失败，三项已在串行53项专项修复闭环；新增记忆换绑及相关聊天36项、Memory28项通过，Node23通过，最终analyze零问题。895个不同用例闭环是集合覆盖，不是一次最终全量全绿。最终AOT七档100KiB至256MiB矩阵、暂停/Host重启恢复、撤权/清理通过；256MiB耗时708.931秒，吞吐仍待优化。资源结果见docs/P1_STAGE_06D_REPORT.md及docs/verification/chrome6d_native_file_profile.json。本地验收标签chrome6d-verified-20261201指向005debc。

完整Windows ZIP：build/chrome-6d/Fly-Chrome-6D-Windows-x64-2.0.36-build72.zip（35,685,146字节，443文件/ZIP全条目核验）；独立扩展build/chrome-6d/Fly-Chrome-Extension-0.4.0-final.zip（89,533字节，33文件匹配）。完整目录Windows-Dev必须整体解压，不能只复制fly.exe。工件哈希及源码见docs/verification/chrome6d_builds.json和chrome6d_extension_package.json。安装/用户真实平台验收/回滚见docs/chrome/INSTALLATION.md；未启动新版GUI，不宣称干净Win10/macOS/真实Chrome验收通过。

原web/src/site.php与独立书稿保留；用户原Service/Chrome Profile/Native注册/凭据未自动修改。后续6C段落是历史证据，不当6D最终验收。旧6C缺少本轮来源换绑失效保护，回滚后暂停派生记忆分析/复用；停服、备份后由用户按安装说明恢复完整旧目录。

## 当前交付：Chrome 6C（2026-12-01）

分支`codex/fly-2-sync`，6C基准`c888aca` / `chrome6c-baseline-20261130`；M1文件`c00f034`、M2共享Picker`037afa0`、M3手动平台降级`a9b6d2b`、M4快捷AI/话术`e4b64aa`、M5人工业务行动/网页收集`707367f`、M6独立媒体`1543699`均为本地可回滚检查点。用户授权6C覆盖旧6B停止边界，完成后停在6C、不进入6D、不推送/部署。

源码版本Desktop **2.0.35+71** / Extension **0.3.0** / Service **1.6.0**，Protocol1、Schema26和固定身份不变。复用原文件索引/仓储/AI/Memory/单executor，新增权限默认关闭；文件、独立Quick AI、离线话术、人工客户行动/任务/来源需求和网页主动收集、条件性图片音频入口已实现。真实Provider调用0；网页截图保存尚未实现，平台注入关闭并提供手动复制/下载/添加。

完整Windows已生成：`build/chrome-6c/Windows-Dev/fly.exe`及同级全部依赖；ZIP `build/chrome-6c/Fly-Chrome-6C-Windows-x64-2.0.35-build71.zip`，35640820字节，437文件/ZIP全条目摘要核验。生产源码f07a439、本地标签chrome6c-verified-20261201；Windows正式构建254.8秒。全仓首轮883通过/3跳过/1旧helper路径失败，修正后12项专项通过，885个不同用例闭环；静态零问题、Node14通过、最终原生100KiB至256MiB矩阵通过。未验真实平台/Provider/大文件选择器/macOS与GUI前台，见[6C报告](docs/P1_STAGE_06C_REPORT.md)及[任务清单](docs/DEVELOPMENT_TASKS.md)，不能宣称一次最终全量全绿。新机器完整复制源码含隐藏.git可保留分支/提交；构建包必须整个目录迁移，不能只带exe。

请先阅读AGENTS和当前6C报告/安装说明，再检查实际Git状态。原`web/src/site.php`及独立书稿工作保留，原生产Service/注册/Profile未自动改动。用户要测试新版时先保存并通过旧设置停旧后台，再按[升级说明](docs/chrome/INSTALLATION.md)由用户Check/必要时ReplaceExisting；不要由接续代理自动改注册或杀原后台。

下方6B及更早交付是历史记录，不能把其工件/测试当作6C验收。

## 当前交付：Chrome 6A-R / 6B（2026-11-30）

分支`codex/fly-2-sync`。接收基准`4d032ee`，原本地6A保存为`1f486e4`；6B主体`1e010a3`，并发准入/持久幂等回执修复`e81688c`。当前版本Desktop **2.0.34+70**、Extension **0.2.0**、Service **1.5.0**、Native Messaging **Protocol1**、SQLite **26**。本阶段用户已明确授权Chrome，覆盖下方UI2的历史停止边界；本轮结束停在6B，不进入6C，不推送或部署。

保留原客户/任务/订单/文件/AI/Memory、扩展ID `aedkbfkpaakddjnknbdaehlnlcbfkeia`、Host `com.flyproduct.workspace.dev`、Chrome Profile及原配对；新增聊天/分析/记忆权限单独授权。新增正式聊天七表、消息修订/保守去重、Capture/Analysis双检查点、主动导入/选中或已渲染范围、原AiCore异步增量/缓存/候选记忆/商务回复及Copilot四页。没有自动历史滚动、后台全联系人采集、自动发送或Chrome保管Key。

完整Windows测试包：`build/chrome-6b/Fly-Chrome-6B-Windows-x64-2.0.34-build70.zip`；解压运行`Windows-Dev/fly.exe`，必须保留旁边全部依赖、`fly_service/`、`native-host/`及`chrome-extension/`，不能只复制exe。构建/逐文件哈希/测试的最终实际状态以[6B报告](docs/P1_STAGE_06B_REPORT.md)、[构建证据](docs/verification/chrome6b_builds.json)和[安装升级说明](docs/chrome/INSTALLATION.md)为准；本次无APK或安装器，不把旧UI2包当6B交付。

最终验收：全量851通过/3后端依赖跳过/零失败，25分34秒；analyze零问题21.6秒；Windows构建67.6秒、完整427文件及ZIP核验通过。工件源码清单`1b57f78`，本地验收标签`chrome6b-verified-20261130`。ZIP为35460054字节，SHA256 `C7B14B84409AE8CBC8CDB09FB5B84A90207EEB7605CAB3EBC41C0640A6CED123`；不是签名安装器或已通过干净Win10安装的声明。

**先保存工作并用旧版设置停止旧后台，再使用完整新版目录。** 已有扩展优先备份并替换原加载目录的代码再重新加载，不卸载扩展或清空Profile。Host先只读Check，确需切换时由用户手动执行文档中的ReplaceExisting；本轮没有改用户注册或原运行后台。

Schema25→26先生成一致升级快照；代码回滚不能让旧25程序直接打开26库，应停服并在隔离目录还原旧快照，升级后的新数据不在旧快照中。真实WhatsApp账号/原配对端到端、真实模型质量/账单及干净Win10安装未验；macOS Host入口尚未实现/验证。明文密钥工具输入被自动审批拒绝，Provider请求0次，未尝试绕过；后续实测应由用户在隔离目录的AI设置亲自配置OS凭据。原官网和书稿修改保留且未夹带。

以下各阶段为历史记录，当前版本、源码与停止边界以本节及6B报告为准。

## 当前交付：UI 2.0 Jade & Ink（2026-11-29）

分支`codex/fly-2-sync`，基准8910e2f / `ui2-jade-ink-baseline-20261129`，生产源码`8667c17`，本地验收标签`ui2-jade-ink-verified-20261129`。新包版本**2.0.33+69**。自适应主从比例、阅读优先详情、真实Cockpit/有限预览/完整行动抽屉、独立手机列表/胶囊导航/吸顶、减少动态效果及主题已实现。Schema25/Service1.3.0及原业务、财务、AI、权限/同步不变；0收费调用，无新增依赖，不推送/部署，不进入下一阶段。

- Windows安装器：`dist/Fly-UI2-Jade-Ink-Setup-2.0.33-build69.exe`。
- 安卓原签名：`dist/Fly-UI2-Jade-Ink-Android-2.0.33-build69.apk`。
- 便携完整目录：`build/windows/Fly-UI2-Jade-Ink-Windows-x64.zip`，解压后运行Release/fly.exe，不能只复制exe。

**真实验收**：48组矩阵、164最终实际截图/8样板、4独立Golden、analyze38.7秒零问题、隐藏Windows Profile/独立Service及完整工件核对。首轮全量816通过/13失败/3跳过，相关复验39通过/2失败后两项9秒通过，13项闭环/829个不同用例，不宣称一次最终全量全绿。干净Win10安装、Android真机、macOS/iOS、系统DPI/读屏、前台负载与Windows签名分发未验证。

先保存工作并停止旧后台再更新，保留用户数据；回滚先完整备份和隔离验证。官网`web/src/site.php`和独立书稿的原修改未夹带。完整证据/问题/回滚见[报告](docs/P1_5_UI_V2_REPORT.md)、[任务](docs/DEVELOPMENT_TASKS.md)、[工件](docs/verification/ui2_builds.json)。下方旧阶段内容仅作历史，以本节为准。阶段已结束，等待用户测试反馈。


## P1.5 UI/UX 已交付（2026-11-29）

分支codex/fly-2-sync，最终代码`209628a`，本地标签`p1-5-ui-verified-20261129`；基准86f8c61。Calm主题、响应式导航/多栏、真实工作台/客户/订单财务/任务日历/文件及已有AI界面已实施。schema25 / Service1.3.0 / 业务、财务、AI、同步契约不变，收费API调用0。原官网和独立书稿未夹带，不推送或部署，不进入下一阶段。

**测试包**：Windows安装器`dist/Fly-P1_5-UI-Setup-2.0.32-build68.exe`；安卓`dist/Fly-P1_5-UI-Android-2.0.32-build68.apk`；便携ZIP`build/windows/Fly-P1_5-UI-Windows-x64.zip`，必须完整解压运行Release/fly.exe。原Android签名匹配。不要把第五阶段旧成品当本次UI交付。

**真实验证**：全量814通过/3跳过/1临时目录清理失败，夹具修后该项独立28秒通过；覆盖816个不同用例，不声称一次全量全绿。月历性能小修后23项/23秒通过、analyze零问题/22.8秒。40组尺寸矩阵、144张实际渲染、原生隐藏Profile与独立Service已记录；干净Win10安装、Android真机、Mac/iOS、原生DPI/读屏未验证。所有结果及资源/回滚/后续边界以[报告](docs/P1_5_UI_REDESIGN_REPORT.md)、[任务](docs/DEVELOPMENT_TASKS.md)、[工件摘要](docs/verification/p1_5_builds.json)为准。

更新前保存工作并停止旧后台；使用安装器或完整新版目录，不只换exe、不删库。需要回滚时先完整备份并在隔离副本验证。UI阶段结束，等待用户下一步授权。

以下为历史阶段记录；当前交付、测试范围和停止边界以以上P1.5章节及对应报告为准。

## 第五阶段已完成（2026-11-26）

分支`codex/fly-2-sync`，开发基准8793f58 / p1-stage05-baseline-20261126；M1客户工作流254b4fd、M2行动ce6514b、M3复盘cda9d5d、M4主体c609ee9，最终功能冻结`38a9f90`（含计划防重和人工回复编辑修订）。正式Service1.3.0 / schema25 / ai.business.workflow.v1 / 工作流v.6。最终本地标签p1-stage05-verified-20261126，未推送。全量794通过/3个环境依赖跳过/零失败（688.4秒），全项目analyze无问题（24.6秒）。实际完成/未验证只认[第五阶段报告](docs/P1_STAGE_05_REPORT.md)和[任务](docs/DEVELOPMENT_TASKS.md)，下方前四阶段为历史。

客户分析/谈判/回复→计划/人工确认→原收集箱真实任务→执行反馈/复盘→待验证经验→原记忆审核已实现，原页面与业务ID保留。术语用enterprise memory，工作流/行动用现有AI Job JSON，仍是schema25、同executor，未新建业务数据库。AI本身没有任务写入工具；本机写许可默认关闭，逐项可信确认后原命令/版本/来源/权限与幂等事务执行。

真实DeepSeek本轮六次合成调用，链路/缓存/隔离任务通过，但发现首单历史/篇幅/建议数量等语义局限；最终v.6加本地回归与守护，未再付费复验。临时Key与目录已清理，不能把测试Key复制到普通配置或新用户业务目录。Mac、其他Provider真实调用与账单继续未验证。

升级需先保存工作、用旧版设置停旧后台/关旧窗口，再用完整新版Release目录，不能仅替换exe；旧1.2会被能力检查拒绝，不删库。旧窗口已关闭时可在任务管理器结束本用户Fly Service再重开。代码回滚先完整备份、停服并在隔离副本验证，旧版不理解工作流历史隔离。原官网/独立书稿修改保留且不夹带。Windows release构建130.1秒、配套175文件及便携ZIP完整性/包内摘要通过；程序为`build/windows/x64/runner/Release/fly.exe`，便携包为`build/windows/Fly-P1-Stage05-Windows-x64.zip`（解压运行Release/fly.exe）。本轮没有安装器/APK；Win10新装和Mac未验证。第五阶段到此停止，不进入第六阶段，不推送/发布/部署。

## 第四阶段已完成（2026-11-26）

当前完成本机长期记忆系统，分支`codex/fly-2-sync`，基准 `9dd3496` / `p0-stage04-baseline-20261125`，最终生产源码`f338f46`，收尾本地标签`p0-stage04-verified-20261126`。正式服务1.2.0、schema25；先看[第四阶段报告](docs/P0_STAGE_04_REPORT.md)、[记忆设计](docs/MEMORY_DESIGN.md)、[任务](docs/DEVELOPMENT_TASKS.md)。下列第一至第三阶段段落是历史交付记录。

六类人工/候选记忆、来源与修订、显式增量提取、缓存和助手预览均复用原Service及AI作业。模型只能建议，人工确认/冲突处理后才能进入可用记忆；Provider/HTTPS地址权限和来源变化在发送前重检。默认不后台付费分析，没有第五阶段Agent、Chrome或手机记忆功能。官网与独立书稿原修改不属于本阶段提交。

**升级**：结束活动AI并保存工作，在设置停止旧后台、关闭全部旧Fly窗口，再使用完整新Release目录；不要只换exe或删库。新版会先生成schema24一致快照再升级。旧程序不能打开25库，回滚在停服后恢复升级前快照到隔离目录；新阶段新增数据应先完整备份。实际验证与剩余风险只认第四阶段报告。

最终全量763通过/3个同步服务器依赖跳过/零失败（759秒），全项目analyze无问题（20.9秒）；五次真实DeepSeek合成有界调用通过，临时凭据和测试目录已清理，费用未知。Windows验证构建`build/windows/x64/runner/Release/fly.exe`与完整Service包175文件校验通过；本轮未生成安装器/APK、未推送/部署，Mac、其他Provider真实调用、真实注销登录和全新Win10安装仍未验证。第四阶段到此停止，下一阶段需另行授权。

## 第三阶段开发接续（2026-11-25）

用户已授权AI业务只读访问，覆盖第二阶段停止边界。新入口见[第三阶段报告](docs/P0_STAGE_03_REPORT.md)、[业务访问](docs/AI_BUSINESS_ACCESS.md)、[工具](docs/AI_BUSINESS_TOOLS.md)、[权限](docs/AI_DATA_PERMISSIONS.md)。基准5deee8c/本地标签p0-stage03-baseline-20261125；查询与上下文模块检查点c6ed6a2。原官网与书稿仍保留，不夹带提交。

仍是单Dart Service+同executor、schema24，不改旧业务数据；权限默认关闭，普通AI不读业务，家庭财务排除。新增助手模式、可选JSON解析、预览、来源与分析历史；没有长期记忆/Chrome/手机/Drive/支付。最终测试、工件和真实Provider结果只认第三阶段报告，不把前一阶段安装器自动当成本轮成品。

追加授权：DeepSeek已完成4次合成业务及2次隔离真实客户请求；真实客户正文不进公开证据，原库SHA256不变，临时库和密钥已清理。新配置默认关窗保留后台并在首次选定目录后登记当前用户登录启动，旧显式关闭设置保留，仍可手动停止。用户登录启动不等于系统启动即以管理员服务运行；Mac/实际注销登录未验证。

第三阶段最终本地标签`p0-stage03-verified-20261125`，未推送。全量727通过/3跳过、追加回归及最终analyze无问题；Windows验证构建`build/windows/x64/runner/Release/fly.exe`须带整个Release目录，helper已无控制台且175文件校验通过；本轮没有重新生成dist安装器/APK。实际交付范围、资源和未验证项看第三阶段报告，不使用旧包测试新功能。

## 当前状态：2026-11-25

先读[AGENTS](AGENTS.md)、[任务](docs/DEVELOPMENT_TASKS.md)、[第一阶段](docs/P0_STAGE_01_REPORT.md)、[第二阶段](docs/P0_STAGE_02_REPORT.md)。正式服务是根 `bin/fly_service.dart`，`packages/fly_service`是旧health原型。

独立Dart/Drift单数据拥有者；客户任务主要读写走认证API，其余旧仓储临时走desktop专属兼容通道，不能给AI/扩展SQL权限。schema22命令回执、当前24本机AI六表，保留旧业务ID和家庭财务私有边界。

第二阶段已加入AI核心、三家协议、设置与助手；无官方AI网关。DeepSeek普通/多轮流式/思考及Pro共4次真实短文本验证通过，临时密钥已清理；Qwen/OpenAI、账单效果和Mac未验证，不宣传全部Provider验收完成。密钥不在普通备份，新电脑需重新配置。

本轮Windows最终analyze无问题、全量698通过/3跳过/零失败；release编译及随包helper独立运行通过。AI实现03c4758，收尾本地标签p0-stage02-verified-20261125，未推送；验证构建不是已签名正式安装器，完整工件/资源/未验证项以第二阶段报告为准。完成本阶段后停止，后续业务检索/记忆需另行授权。

用户追加DeepSeek真实授权后，修复AI客户端无参数POST，新增37项专项回归通过、全项目analyze无问题、Windows重新编译107秒通过；真实调用4项与费用未知范围见报告。追加本地标签p0-stage02-deepseek-live-20261125，保留原标签不移动；没有向实际业务数据目录写入密钥或测试记录。

固定SDK `dart build cli`编译helper并携带SQLite原生lib；桌面构建后执行 `scripts/build_local_service.ps1`，不能只搬旧exe/build68安装包。源码版本号未自动升级，工件与检查点看报告。旧schema22程序不能直接开新库。

原网站 `web/src/site.php`和独立书稿未提交工作不属于本轮，不混入架构提交。以下旧版本/未提交描述为历史。

## 2026-11-24 架构升级审查与首个Service原型

先读根[AGENTS](AGENTS.md)、[产品路线](docs/PRODUCT_ROADMAP.md)、[架构](docs/ARCHITECTURE.md)和[任务清单](docs/DEVELOPMENT_TASKS.md)。本次明确Local-first/BYOK/BYOS，官方不接收业务资料/AI结果/Key，覆盖旧官方云业务同步规划；旧代码保留，生产服务尚未部署或清理。

已建立八份设计文档、真实schema21/依赖初筛证据和独立纯DartService认证health原型；原型不打开业务库、不接AI/Chrome、不加入App启动，不是正式常驻后台。设计检查点a0d7c61，S0实现独立本地保存；未推送。28项新测试及43项联合回归、静态检查、Windows原型AOT实跑通过。全客户端基线598通过/3跳过/20失败，不能称全量通过，待G0逐项修复；后台86通过。详见[证据与失败清单](docs/architecture/audit_20261124/README.md)。

Windows App仍build68、Android仍build67，均未重打，不包含新原型。既有家庭财务/源码和官网/书稿修改仍在未提交工作区；本轮可回滚提交只覆盖架构文档与S0模块，不能据此认为远端/干净clone已包含整个当前工作区。迁移仍需完整带走目录、.git、私有身份和真实资料。

## 最新Windows成品：家庭财务 build68（源码尚未提交）

[Windows安装器、便携包与校验](docs/release/fly_2_0_32_build68_windows.md)。2026-11-21仅打包Windows，未新增Git提交、安卓构建或部署。

2026-11-21：桌面新增默认隐藏的“家庭财务”，在设置→导航开启，覆盖月度分类/总预算、跨月专项、实际账单、固定待付、账户资产与借还款；“我的聚焦”默认隐藏并可独立恢复。用户明确仅保存在当前电脑、纳入电脑备份，不参与同步，Android/iOS不展示。主区域整块使用，分总览/月度计划/账单/资产负债四页签。93项相关回归和全项目静态检查通过，另有迁移/备份验证。当前源码SQLite **21**；现有build67仍SQLite20且不含本功能。随后按用户要求已打包Windows **2.0.32+68**，Android仍build67；源码未提交，**迁移须完整带走未提交工作区**，不能仅克隆已提交分支。[实现、截图与迁移边界](docs/release/family_finance_20261121.md)。

## 上一轮两端成品：Windows / Android build67

2026-11-20：Windows/Android **2.0.31+67**，源码`dd1aa05d5aaa6c893e8c5db9a885440e629d15a4`。包含客户创建保留级别、财务备注/多附件、任务说明框减半、空列表清空旧详情和客户/订单标签界面简化，历史数据保留。36项回归、全项目静态检查、两端构建、原签名和包核验通过。两端均需升级后再编辑财务多附件记录。[交付与下载](docs/release/fly_2_0_31_build67.md)。无新增真机/Apple验收或部署。

## 最新源码修改：任务详情与客户/订单简化

2026-11-20：任务补充说明框约减半；空客户/订单列表清空旧详情和扩展；客户保留单选级别导航，移除客户/订单标签选择入口与详情标签，历史数据保留。36项相关回归及全项目静态检查通过，随后已提交并纳入build67，详见[开发记录](docs/release/workspace_simplification_20261120.md)。同日上一轮财务附件等修改继续保留。

## 最新源码修改：客户创建目录与财务多附件

2026-11-20：新建客户保留当前级别目录；财务“类型”改为“备注”；补齐附件回显、多选/拖入、移除与替换、失败保留输入。25项相关用例通过。随后已纳入build67，build66不含这些修改。实现、兼容边界和验证见[开发记录](docs/release/customer_financial_edit_20261120.md)。

## 历史成品：Windows / Android build66

2026-11-17：Windows/Android **2.0.30+66**，源码`3255fe1b01e76dcf4dbea23bec578a50edf8ac54`。启动至少5分钟且空闲90秒后才维护，电脑备份使用工作线程，手机不自动备份；没有设备时等待连接并停止同步/扫描，在线采用LAN事件通知、45秒心跳和5分钟兜底。云同步/登录入口隐藏。39项不同用例、全项目静态分析、两端构建和原签名核验通过。[修复与下载](docs/release/idle_lan_scheduling_20261117.md)。两端均需升级；没有新增真机或Apple验收及服务器部署。

## 历史成品：Windows / Android build64

2026-11-13：2.0.28+64，源码`7269ffbf905b79c99c9b9804040a6e8f7267554c`。修复客户状态单击等待双击判断的问题，单击立即选择，保留桌面双击编辑、精简角标及手机仅选状态。8项相关交互/布局用例和静态检查、两端构建及原签名/包核验通过。[交付和下载](docs/release/fly_2_0_28_build64.md)。无新增真机/Apple验收或部署。

## 历史成品：Windows / Android build63

2026-11-13：2.0.27+63，源码`e412a1290beed7c410f4bfe192a3b8c89d383841`。手机仅选择客户状态，隐藏新增/编辑/删除；桌面改为右上角小圆红叉、限定悬停范围并恢复标签间距。18项相关用例和静态检查、8项提交后重复复验、两端构建及原签名/包核验通过。[交付和下载](docs/release/fly_2_0_27_build63.md)。原签名、书籍配置、SQLite20和后台0005保持；没有新增真机/Apple验收或部署。

## 历史成品：Windows / Android build62

2026-11-13：2.0.26+62，构建源码`62d922c154cc0a4e04fa94532cc1678fef769f48`。客户导入自动创建缺少的级别/状态，新建客户支持状态新增、改名和红叉停用，历史客户保留状态；两端均需更新。48项相关用例和静态检查、6项重复界面复验、12项提交后复验、两端构建和原签名/版本/包核验通过。[实现](docs/release/customer_status_custom_20261113.md) / [交付与下载](docs/release/fly_2_0_26_build62.md)。

原书籍配置、SQLite20、后台0005和原两种安卓签名保持。没有新增物理设备/Apple验收或部署发布，原网站及独立书稿修改保留。最终文档提交用git log -1核对。

## build62功能来源：客户导入与动态状态

2026-11-13：确认导入时自动创建缺少的级别/状态；新建客户状态标签支持红叉删除、双击/长按改名和末尾加号新增，历史客户保留原状态。48项相关用例、6项重复界面复验及静态检查通过。[实现与证据](docs/release/customer_status_custom_20261113.md)。随后已保存并推送源码、测试和公开文档，交付Windows/Android build62；旧build61不含本轮功能。迁移完整复制工作区与.git，私有配置、安装包及真实资料另行安全带走。

## 历史成品：Windows / Android build61

2026-11-13：2.0.25+61，构建源码`ef10d479a0ab2bfb22d077025fa3cb4d3ff821bf`。包含实体文件改名及新建客户弹框修复；50项相关用例和静态检查已通过，本次对提交源码重复复验12项关键用例，并完成两端构建、原签名/版本/安装包核验。[修复](docs/release/file_rename_customer_layout_20261112.md) / [交付和下载](docs/release/fly_2_0_25_build61.md)。

原书籍配置、SQLite20、后台0005和原两种安卓签名保持。原网站及独立书稿修改保留，没有新增真机/Apple验收或部署发布。

## build61功能来源：文件实体改名与客户弹框

2026-11-12：修复文件只改显示名，以及新建客户姓名/导入模板入口裁切。50项相关用例、静态检查、真实局域网改名和隔离界面渲染验证通过。[实现与验证](docs/release/file_rename_customer_layout_20261112.md)。后续按2026-11-13要求，源码、测试和文档已保存并交付Windows/Android build61；旧build60不包含此次调整。完整复制工作区及.git可迁移，安装包、私有配置及真实资料另行安全带走。原网站和书稿修改保留。

## 历史成品：Windows / Android build60

2026-11-12：2.0.24+60，构建源码`eab04c579145235585198f0cef015588ff604d31`。修复大视频反复同步校验、播放进度重建纹理，以及关闭/报错/重试的资源释放。43项相关用例、静态检查、独立原生Windows样例与合成文件AOT验证、两端构建和安装包/原签名/版本/内容核验通过。[定位与验证](docs/release/video_performance_20261112.md) / [交付与下载](docs/release/fly_2_0_24_build60.md)。

校验缓存为进程内、有时间及文件状态边界；新下载仍强制完整校验。原视频内容/画质、SQLite20、后台0005、原书籍配置和两种安卓签名保持。用户原视频和Android真机待用户验收；没有新增Apple构建、部署或官网发布。原网站和独立书稿修改保留。

## 历史成品：Windows / Android build59

2026-11-12：2.0.23+59，构建源码`980f23ea3774b2a4c1e64b816270e7e52599e387`。包含资料库默认隐藏、电脑文件右下角新建文件夹“+”、空白处查看/排序/粘贴/刷新菜单。40项不同的相关用例、7项提交后复验、静态检查、两端构建和安装包/原签名/版本/内容核验通过。详见[交付与下载](docs/release/fly_2_0_23_build59.md)。

SQLite20、后台0005、原书籍配置和两种安卓签名保持。没有新增真机/Apple验收、部署或官网发布；原网站及独立书稿修改保留。安装包与私有配置不在Git，迁移须单独带走。

## build59功能来源：资料库默认隐藏、桌面文件按钮与右键菜单

2026-11-12，build58之后：资料库默认隐藏，可在桌面“设置 → 导航”开启；文件页右下角“+”在当前目录新建文件夹，空白处右键新增查看、排序、粘贴与刷新。40项相关用例和静态检查通过，三种窗口实际渲染已检查。普通文件剪贴板导入与Fly内剪切移动已接入，外部文件夹递归粘贴尚未做。详见[源码续补](docs/release/desktop_files_context_20261112.md)。

后续按用户要求，功能源码已提交并打包Windows/Android2.0.23+59。下面的旧build58成品不包含这些调整，最新交付见上方build59。

## 历史成品：Windows / Android build58

2026-11-12：2.0.22+58，构建源码`8660efcbf450a266ffb85c8e3c5bd46f3a84c591`。手机隐藏数据导入导出，电脑一级搜索移除并上移导航，我的文件下自动显示根目录快捷入口；Android同时包含build50之后的媒体、文件和匿名统计/更新功能。48项相关回归、静态检查、两端编译及安装包/原签名/版本/内容核验通过。SQLite20、后台0005、原书籍配置及原两种安卓签名保持。详见[交付与下载](docs/release/fly_2_0_22_build58.md)。

没有新增真机或Apple验收，没有后台部署；原网站和独立书稿修改保留。安装包与私有配置不在Git，迁移需单独带走。最终文档提交用git log -1核对。

## build58功能来源：手机导入导出与根目录快捷入口

2026-11-09，build57之后：Android/iOS隐藏客户批量导入、模板、客户/订单导出和设置中的导入导出，保留单个客户创建、文件添加/图片/拍照/分享及正常同步。电脑一级导航移除全局搜索图标，模块上移，Ctrl+K保留；“我的文件”侧栏仅列根目录文件夹，不展开子目录，目录变化实时更新。见[本轮说明](docs/release/navigation_folder_shortcuts_20261109.md)。随后按用户要求打包Windows/Android build58，已包含本次调整。

2026-11-12验证收尾：48项相关回归通过，静态检查无问题；源码已提交并完成Windows/Android build58，原网站与独立书稿修改保留。

## 历史成品：Windows build57 / 后台0005 / Android build50

2026-11-09：源码/Windows **2.0.21+57**，构建源码`2cb533947d9318065c7a79fb897e229177c32586`。新增极简匿名安装1/每日启动2、客户创建框简单Excel导入/模板、官方Windows/Android更新检测。没有其他统计事件，不关联账号或业务资料，局域网/自建同步不接收官方统计。后台沿用现有PostgreSQL，迁移0005；Ubuntu仍推荐Python原生部署，管理页和更新目录配置见[详细命令](server/deploy/analytics-updates.md)。客户端全量539通过、3跳过，后台86通过，应用静态检查、Windows构建和包核验通过。修复文件名提示抢手机长按，未改原网站和书稿。

Android源码包含新功能，现有2.0.14+50 APK不包含本轮改动，本轮未重打。Docker、Nginx、生产PostgreSQL、真实Ubuntu以及Apple平台未验证。原书籍配置、客户端SQLite20、正式签名和1.0基线保留。[本轮交付与包](docs/release/anonymous_import_updates_20261109.md)。

最后整理：2026-11-12。请先阅读本文件，再阅读 [完整产品需求](docs/handoff/FLY_REQUIREMENTS.md)。这是已开发的软件，不是从零创建的项目。

## 历史Windows build56 / 当前Android build50

2026-11-07：源码/Windows **2.0.20+56**，构建源码`952aa3f3c877fb47cd74047d0fd8ea54c6bf8b91`；Android仍2.0.14+50。修复鼠标轻移误触原生拖出及自身文件落回导入；明确拖动才交给系统，松开后的平台调用取消，查看器覆盖时不接收后台拖入。补回扁平文件夹接收内部长按拖动，保留右键/批量移动及PDF/Office系统打开。60项相关回归、静态检查、Windows构建和包核验通过；OLE实际拖出到接收软件仍待用户验收。[交付与建议](docs/release/file_click_drag_20261107.md)。

媒体功能保留，iOS转换仍待Mac/Xcode与iPhone验收，Live为照片和视频两个文件。SQLite20、后台0004、原书籍配置和1.0基线保持；原网站/书稿修改未纳入。PDF/Word查看及产品发展建议未自动排期或实现。

## 历史Windows build55 / 当前Android build50

2026-11-07：源码/Windows **2.0.19+55**，构建源码`8719f7be35ae1323af36351ae656de034ff14edf`；Android仍2.0.14+50。用户已批准按格式兼容→图片连续浏览→视频播放开发。iOS原生转换代码写入，但尚未在Mac/Xcode或iPhone验证。图片支持同目录/同业务记录连续浏览、缩放、滑动/键盘、分享；视频支持播放、进度、音量、应用内全屏、重试、后台暂停与释放。Live导入输出照片与视频两份普通文件，单卡归组未做。50项相关回归、静态检查、Windows隔离原生播放及安装器/ZIP核验通过；未做Android/iOS实机验收，未重跑整套客户端。[最新交付](docs/release/media_viewers_20261107.md)。

SQLite20、后台0004、云端不传媒体、原书籍配置与1.0基线保持。Windows新增fvp/MDK/FFmpeg动态库；CMake自动下载并校验固定SDK，许可材料随包保留。原网站及书稿修改未纳入；私有配置、原密钥、dist及真实数据仍须单独安全迁移。

## 历史Windows build54 / 当前Android build50

2026-11-07：源码/Windows **2.0.18+54**，构建源码`22c49b0b8e9b973cf66ea9b3dd510bb982504bb2`；安卓仍2.0.14+50。文件项右上角拖出小图标移除，保留整项拖动和多选。小/中图标与手机相册统一使用带底色的缩略图框，横图、竖图、PDF及待下载图片排列整齐，图片完整等比居中。保留路径导航、右侧设置、彩色文件夹、文件夹移动及文件名扩展名。30项相关回归和静态检查、Windows安装器/ZIP核验通过；未重跑整套客户端或进行实机验收，PDF仍为类型封面。[最新交付](docs/release/file_thumbnail_frames_20261107.md)。

SQLite20、后台0004、原书籍配置及1.0基线保持。原网站和书稿修改未纳入；私有配置、原密钥、dist和真实数据须单独安全迁移。

2026-11-07后续用户已批准实施FILE-25，覆盖FILE-24仅记录限制；iOS原生导入代码已写入但Mac/Xcode与iPhone未验收，不能标记苹果平台已完成。Live保留照片与视频两份普通文件，单卡归组未做。实际实现见[本轮交付](docs/release/media_viewers_20261107.md)。

## 历史Windows build53 / 当前Android build50

2026-11-07：源码/Windows **2.0.17+53**，构建源码`7ba4a9f1d436b50efe45860fd4c9275d3eeaea4d`；安卓延续上一轮要求不构建，仍2.0.14+50。文件搜索下方为可返回的主页/目录路径，深路径滚动且主页固定；顶部右侧三点设置集中视图和排序，导入在其左侧。文件夹略放大且列表颜色一致，长名称保留前后及扩展名，菜单使用文件详情；文件夹右键/手机长按支持移动整棵目录，防止自身/子目录循环和同名覆盖，保留实体及关联。30项相关回归与静态检查通过，Windows安装器/ZIP核验通过；没有新增PDF正文缩略图，没有整套客户端或实机验收。

SQLite20、后台0004、原书籍配置、1.0 master保持。网站和独立书稿修改未纳入交付，私有配置、原密钥、dist及真实数据另行安全迁移。[最新交付](docs/release/file_navigation_20261107.md)。

## 历史Windows build52 / 当前Android build50

2026-11-07：源码/Windows **2.0.16+52**，构建源码`519630bbbc562f7119abdefd90d443fea0ede45c`；安卓按上一条要求不构建，仍2.0.14+50。客户详情新建订单统一PI/状态弹框，取消不创建空订单，成功关联当前客户并选中订单；桌面文件夹缩小占位，采用层叠纸张图标，图片放大保留完整比例，文档使用类型封面。保留原视图偏好、右键及批量操作。60项相关回归和应用lib/test静态检查通过，Windows安装器/ZIP核验通过；没有新增PDF正文缩略图引擎，没有重跑整套客户端或实机验收。

SQLite20、后台0004、原书籍配置、1.0 master保持。原网页和独立书稿工作区修改未纳入交付。私有配置、密钥、dist和真实数据另行安全迁移。[最新交付](docs/release/customer_files_20261107.md)。

## 历史Windows build51 / 当前Android build50

2026-11-07：源码与Windows **2.0.15+51**，构建源码`89f9a3a28124cd541a3958d89d2cfd26ef74983e`；安卓按用户要求不构建，仍2.0.14+50。手动每排12件×20层生成一整组240件，超宽800mm保留并标红，剖面/3D/汇总一致；推荐8×26只是参考。新手动规则保存重开有效，旧方案原坐标不自动改写，重新编辑12与20后采用新规则。95项相关回归和应用lib/test静态检查通过，Windows安装器/ZIP核验通过；未重跑整套客户端或实机验收。

SQLite20、后台0004及原书籍配置保持。源码和交付记录保存2.0分支，最终提交用git log -1核对，1.0 master不改；原网站及独立书稿工作区修改保留。私有配置、密钥、dist和真实数据另行安全迁移。[最新交付](docs/release/manual_grid_20261107.md)。

## 历史Windows / 当前Android build50

2026-11-07：源码与Windows/Android **2.0.14+50**，构建源码`4293db91a9e2086c007e5bd32c9df3b931ff1bb9`。修复自动保存失焦、连续输入15变5、光标重置及手机搜索旧值回填。保持复盘完成后答案卡片，切换记录不残留草稿。新增输入13项及相关模块共171项回归通过、0项跳过，应用lib/test静态检查及两端构建/包校验通过；未重跑整套客户端或真机验收。

原正式/原测试安卓签名、书籍配置、SQLite20、后台0004保持。源码和交付文档保存2.0分支，最终提交用git log -1核对；1.0 master不改。原web/src/site.php和独立书稿修改保留，私有配置、原密钥、dist及FlyData要另行安全迁移。[最新交付](docs/release/input_continuity_20261107.md)。

## 历史Windows build49

2026-11-06：源码/Windows **2.0.13+49**，构建源码`7a5182fe3c34070a8657194785c2b4090ad3de34`。首次添加后必须使用A/B等剩余区域，支持点剖面区域选货和向区域卡拖放，避免通用入口将第二组放回柜底。剖面右键支持XYZ旋转90度与移除，支持撤销；非法旋转拒绝并提示。旧方案原坐标保留，数量清空、移除及空间修复继续有效。76项装柜相关回归、应用lib/test静态检查和Windows构建/包核验通过；未重跑整个客户端。

Android仍2.0.10+46（手机隐藏工具），SQLite20/后台0004不变。修复与文档提交推送codex/fly-2-sync，最终提交用git log -1核对；1.0 master不改。原web/src/site.php和独立书稿工作区修改保留。私有配置、原密钥、dist和FlyData仍要单独安全迁移。[最新交付](docs/release/cargo_areas_20261106.md)。

## 上次Windows build48记录

2026-11-06：源码/Windows **2.0.12+48**，构建源码`f4a39890a4de5ae3826b3343999898b55caa46aa`，安装器和便携包已核验。清空/0实时按0件计算、保留输入行、每组直接移除、手动撤销、保存重开及来源数量已修复。65个不同相关用例通过（64项范围回归＋追加三组场景1项），应用lib/test静态检查通过，未重跑整套客户端。

Android最新仍为2.0.10+46（手机隐藏工具），SQLite20、后台0004不变。手动模式新增兼容的layoutV3 JSON字段，没有数据库升级。修复及交付文档已提交推送codex/fly-2-sync；保留原官网web/src/site.php和独立书稿未提交修改。1.0 master不改。[本次交付](docs/release/cargo_quantity_20261106.md)。原密钥、私有配置、dist及FlyData仍单独安全迁移。

## 上次Windows build47记录

2026-11-06：源码**2.0.11+47**，装柜修复源码`adb813b675c1c819c6fce0ef2103fa22157d1abd`；Windows安装器和便携包已验证。Android最新仍为**2.0.10+46**（手机隐藏工具入口），后台0004、SQLite20不变。恢复人工/普通货物剩余空间、实际剖面、目标选货、撤销及重开；59项装柜用例通过，应用lib/test静态检查通过，未重跑整套客户端。

装柜修复与交付文档已提交并推送`codex/fly-2-sync`。原有官网web/src/site.php和独立书稿目录的未提交工作保留，没有纳入本次提交。1.0 master不改。见[本次交付](docs/release/container_spaces_20261106.md)。私有配置、原密钥、dist、FlyData仍单独安全迁移。

## 上次build46记录

2026-11-02：**2.0.10+46**，源码`2d0c95ff7b81d3cb73b817a4858b657602ebf993`，SQLite20、后台0004兼容。移除设备接入码界面、顶部头像即时更新、Fly扫码图解与动画、隐藏检查状态已完成。Windows安装器/便携包及两种原签名APK已核验，相关回归47项通过，静态检查无问题。后台和官网未改，真机及Apple未验收。

分支`codex/fly-2-sync`源码已推送，交付文档与源码均已提交推送；1.0 master不变。以[build46交付](docs/release/fly_2_0_10_build46.md)、CURRENT_STATE和git log -1为准。私有配置、原密钥、dist与真实FlyData不随Git，另行安全迁移。

## 上次build45记录

2026-11-02：**2.0.9+45**，源码`6fdd581802239e9a87eaf50669f43afdeb1f3cf6`，SQLite20、后台0004兼容。客户右键PI开单、六种订单状态、小图标文件夹已完成；Windows安装器/便携包及两种原签名APK已核验。相关回归80项通过，静态检查无问题。后端和官网本轮未修改，真机和Apple未验收。

当前分支`codex/fly-2-sync`，源码与交付文档已正常快进推送origin，最终文档提交以git log -1核对；1.0 master保持不变。此后以[build45交付](docs/release/fly_2_0_9_build45.md)和CURRENT_STATE为准。安装包、私钥、书籍密钥、发件配置和真实FlyData不随Git，另行安全迁移。

## 上次build44记录

**当前交付 build44：**源码 `404aea37047a01d24e29569fbbc2fb21a2995595`，版本 **2.0.8+44**、SQLite schema20、后台迁移0004。Windows安装器/便携包、原正式/测试签名APK及同源原生Ubuntu后台包均已构建核验。用户本轮授权的全部公开工作区（含官网下载页、找回/注销和原生部署）已提交，交付文档另有最终提交；未推送或操作生产服务。[交付与下载](docs/release/fly_2_0_8_build44.md)。

- 分支 `codex/fly-2-sync`，1.0 `master` 固定为 `94efdc2d9ac34feb2f3d1b635302278b4671a414`。
- 本轮七项优化：客户必填单选、五阶段状态、手机单表头、基础复盘保留、桌面平面文件浏览、设置“我的”、默认本地扫码及互斥同步。云端不传图片或文件内容；名字/头像仅保存在本机。
- 客户端：全量运行417项通过、4项发现问题；修正后定向47项全部通过，421个不同用例均有通过记录；未再重复第二次全量。后台全量61项通过，静态检查无问题；真机、真实SMTP和Ubuntu/systemd未验收，Apple未构建。
- 后台推荐 [PostgreSQL + Python 原生部署](server/deploy/ubuntu-native.md)，用户自行部署；服务器、邮箱发件与签名私有配置不进Git，需安全单独迁移。
- 原书籍密钥、长期安卓正式/测试签名和1.0基线不变；安装包在忽略的`dist/`，公开哈希及备案见 [APK台账](docs/handoff/APK_RELEASES.md)。不能用旧build42打开schema20目录。

完整目录包含隐藏`.git`后转移，无需切换分支。远端未推送本轮，单纯clone不能保证拿到build44；私钥、安装包和真实FlyData还要单独核对。以下历史阶段说明以本节、[CURRENT_STATE](docs/handoff/CURRENT_STATE.json)和build44交付为准。

## 从哪里理解软件

2026-10-16 安卓正式签名续补：已建立长期发布身份，备案包仍为 2.0.4+40；后续 release 构建使用 `license_tools/private/android` 中的原签名，公有指纹在 `android/release-certificate.sha256`。迁移须安全带走私有目录，不能因文件缺失重新生成签名。正式签名不能直接覆盖原测试签名版，见 [备案材料与换装说明](docs/release/android_release_signing_20261016.md)。

1. [FLY_REQUIREMENTS.md](docs/handoff/FLY_REQUIREMENTS.md)：产品定位、全部模块、最新有效规则、历史替代、商业与同步、未完成及验收。
2. [MAC_TRANSFER.md](docs/handoff/MAC_TRANSFER.md)：完整目录转移、真实 FlyData 区分、Mac 工具/缓存/平台验收。
3. [SOURCES.md](docs/handoff/SOURCES.md)：跨对话来源、19 份需求附件、代码/报告入口、完整性边界。
4. [USER_REQUIREMENTS_ARCHIVE.md](docs/handoff/USER_REQUIREMENTS_ARCHIVE.md)：127 条历史用户消息及 42 条续补，共 169 条整理摘录；不是待逐条执行的任务单。
5. [attachment_manifest.json](docs/handoff/attachment_manifest.json)：19 份需求文本的可迁移副本、来源及原始/当前副本 SHA-256；副本在 `docs/handoff/sources/`。
6. [CURRENT_STATE.json](docs/handoff/CURRENT_STATE.json)：整理时的版本、Git 和验证快照；继续开发后应重新核对实际状态。
7. [APK_RELEASES.md](docs/handoff/APK_RELEASES.md)：正式/测试 APK 区分、备案字段、包校验值、公开证书及跨电脑签名迁移；小体积公开材料已随 Git 保存，APK 本体仍在忽略的 `dist/`。
8. [内部授权工具](docs/licenses/portable_issuer_20261017.md)：约 2.5 MiB 的 Windows 免安装 EXE，机器码 + 天数/永久生成授权码。成品在忽略的 `license_tools/private/portable/`，内含发码权限，只能安全迁移给可信发码人员，不能放客户包或官网。Fly build 40 测试包仍关闭授权拦截。

资料整合自 Fly1.0、Fly2.0、Fly软件开发、构建 Fly 商业官网、新建分区与网站开发和早期布局对话，并核查本机可见索引。不能保证其他账号或已删除/不可访问的历史也已取得。参考图未全部归档；附带的 [当前界面截图](docs/handoff/screenshots/README.md) 来自隔离测试数据。

## 工程地图

| 目录 | 用途 |
| --- | --- |
| `lib/app/` | 应用、路由、主导航、设置与手机“我的” |
| `lib/core/` | SQLite/Drift、schema、数据根目录 |
| `lib/features/` | tasks、calendar、matrix、customers、orders、files、reviews、account、sync、knowledge、tools 等业务 |
| `lib/shared/` | 设计系统、附件、标签、搜索、备份、通用存储等 |
| `test/` | 客户端回归；部分真正云同步测试需本机临时服务 |
| `server/` | Python/FastAPI 同步服务，生产 PostgreSQL，Ubuntu/Docker/Nginx 部署 |
| `web/` | PHP 产品官网、方案展示和三设备发钥基础；与同步服务不同 |
| `assets/` | 原创知识演示文章、3D 资源等 |
| `windows/ android/ ios/ macos/` | 各平台工程，Apple 平台仍待真实构建验收 |
| `scripts/` | Windows 构建与 Inno Setup 打包 |
| `license_tools/` | 离线授权签发工具/公钥；private 下可能有内部秘密，不读入普通报告或客户包 |
| `docs/` | 各阶段产品、架构、UI、交付、人工验收与本次交接 |

## 必须保持的事实

- Local-first：先写本机，离线可工作。客户、订单、任务独立；一个任务在列表/日历/四象限共用。
- 数据不删、不重新播种、不随 UI 隐藏而删除；数据库增量升级，文件用相对路径和稳定 ID。
- 同步用版本、Outbox、服务端序列、幂等和冲突保留；不要改回设备时间覆盖。
- 手机：客户/订单/任务/文件/我的五入口；任务内部依次切今天/清单/复盘/日历/四象限；右下角新增，放大镜在其上方，点击才展开搜索；隐藏 Fly、设置图标、Ctrl+K、工具和资料库。
- 文件：手机默认文件夹首页、顶部搜索及三点菜单，目录内相册/列表、图片优先、视图记忆、多选分享删除；客户文件入口仅在本机隐藏，可恢复。电脑默认列表；图片直接看，PDF/Excel 系统打开；永久删除清实体且保留同步墓碑。
- 任务按创建倒序；“我的聚焦”最上方增加座右铭。手机日历仅周/月、长按拖动改期与撤销、紧凑全天展开。
- 同步设置默认本地扫码直连，可切换云同步并使用邮箱账号；云端只同步结构化数据与文件信息，不传文件或图片内容。右上角连接按钮直接打开设置，详情保留立即同步。绿色连接不代表实体已齐。
- 手机后台断连，前台恢复上次已开启方式，三次连续失败停止；状态详情有队列、进度、成功时间、错误。
- 桌面资料库默认隐藏，可从设置的导航分类开启；开启后为书籍→章节两级阅读，没有搜索和笔记入口。手机仍隐藏。原笔记保留，新 `.fly` 在本机仅保存密文，不能承诺绝对防破解。
- 官网买断/模块分档/三设备已规划；账户与付款适配器尚未接入，购买关闭。客户端模块限制、跨平台授权和售后仍未完整交付。AI/团队协作只是方向。

## 开发环境与最近验证

原机 Flutter 3.47.7 / Dart 3.13.5；项目 Dart 约束 `^3.13.2`。Flutter 原路径 `D:\ProgramData\flutter`，Android SDK `D:\soft\sdk`，这些是原机路径，不能复制成 Mac 运行环境。

2026-10-14 build 40：全套客户端 328 项通过，分析无问题，含临时 FastAPI 两客户端真实 HTTP 和 20 MiB LAN 文件；Windows/Android 构建成功。2026-10-16：正式 APK 签名、包内容一致性、对齐及 Gradle 签名配置核验通过，最终静态检查无问题；这次签名/文档工作没有重跑整套业务回归。临时服务已关闭。Android/iOS 系统相机、分享、外部打开仍需真机；macOS/iOS 未实编译。

已有用户创建的四个 Flutter skills 已复制为参考资料：[development_skills](docs/handoff/development_skills/README.md)。它们不因复制工程就自动安装到 Mac；不要为写文档或普通改动强行迁移架构。

2026-10-17 内部授权工具：27 项 C# 核心/真实界面断言、11 项实际 Fly 验证服务兼容测试通过，静态检查无问题，单 EXE 异目录启动和真实截图检查通过。未重跑 328 项完整回归；未在真实注册表激活或修改用户试用状态。

2026-10-17 安卓 build 41：本轮完整客户端 344 项通过，包含上述 11 项发码兼容测试、临时 HTTP 双客户端、20 MiB LAN 文件及新手机布局，最终静态分析无问题。检查横竖屏切口安全区、窄屏大字、真实同步记录刷新和客户文件本地隐藏；临时服务已关闭。界面截图保存在交接目录，未连接 Android 真机，厂商系统行为仍需安装验收。

## 给新对话的接续提示

> 这是已有的Fly项目，先读本交接文档、完整需求和APK台账。当前codex/fly-2-sync，源码/Windows2.0.21+57、后台0005、SQLite20；Android仍2.0.14+50且不含本轮客户端新增。已实现匿名安装1/日活2、简单客户Excel导入与官方更新检查，没有其他统计事件或业务关联，详见docs/analytics.md和server/deploy/analytics-updates.md。保留原客户/订单/任务/复盘/文件/媒体/装柜功能，iOS转换和Apple构建仍待真机验收。原1.0、私有密钥、SMTP、正式签名、书籍配置和真实数据不得重置或重建；原网站/独立书稿工作区修改另行保留。生产服务器未部署，后续建议不自动执行。

文档、官网及后续新增资料均使用品牌中性表述，不出现中国品牌名称。之后每次完成开发应同步更新版本/交付状态，不把旧 `dist` 当作新结果。

书籍作者源位于 `book_sources/foreign_trade/`，不随客户包分发。新机阅读器编译需带 `--dart-define-from-file=license_tools/private/book_build_defines.json`；这是内部配置，不能上传或写入普通报告。

## 最新 build 42

客户文件新增按钮、真实新增资料与子目录、响应式三列网格、移除手机账户设置、复盘填完收起成卡片已完成。Windows / Android 2.0.6+42 已打包，完整 352 项通过，静态分析无问题；[本轮记录](docs/release/fly_2_0_6_build42.md)。功能已保存于 311c7b3；安装包、私钥和真实业务数据仍不在 Git。

## 2026-10-18 提交与后续建议

[Git 检查点](docs/release/git_checkpoint_20261018.md)记录实际功能提交、构建证据日期和迁移边界；[外贸工作流与商业建议](docs/product/fly_next_steps_20261018.md)是待确认的产品建议，不作为自动开发指令。当前功能已提交，未来新增工作区修改仍须另行保留。

## 2026-10-18 文件移动续补

手机长按、电脑右键普通图片/文件可选择“移动”，逐层进入目标文件夹或选“我的文件”根目录。手机根目录散文件从“未分类文件”访问；取消不修改数据，不能确认移动到当前位置。客户/订单/笔记关联附件保留既有归属保护。新增源码及验证已于 2026-10-31 保存到 96261db，尚未重新打包，已有 build 42 不包含该入口。见 [本轮说明](docs/release/file_move_20261018.md)。迁移时保留当前 Git 历史，之后新增的未提交修改仍需另行保留。

2026-10-18 批量移动续补：单文件入口之外，多选栏新增“移动”，一次选择目标文件夹或根目录。展示已选数量、处理进度和成功/原地/失败数量；失败项保留选中并可查看逐项原因。原地项不重复写入同步队列，关联附件保留归属；本次同样未重新打包，见 [移动说明](docs/release/file_move_20261018.md)。

## 2026-10-31 列表字段与 GitHub

客户列表新增客户名称、国家、客户状态、最近跟进等表头；订单新增订单号、客户名称、订单状态、订单日期。手机保留卡片并直接显示字段标签。功能与验证见 [列表记录](docs/release/crm_list_columns_20261031.md)，源码均在 96261db；版本仍 2.0.6+42，现有安装包未更新。远端分支及登录/上传结果见 [GitHub 记录](docs/release/github_upload_20261031.md)。

## 2026-10-31 LocalSend 研究

按“先研究、有必要才整合”的要求，已对照 LocalSend 稳定版、主分支固定源码和 v2.2 协议。当前电脑与手机通过 Fly 自有 LAN HTTP 接口同步业务记录及实体文件，没有使用 LocalSend。评估后跳过协议替换，功能代码与安装包不变；11 项现有同步测试通过，包含 20 MiB 实体双向传输。上传已有分片偏移续传，下载仍从头重试；LAN 加密、下载续传、调度及设备发现属于后续建议，没有在本轮实现。详情见 [研究记录](docs/research/localsend_evaluation_20261031.md)。该研究文档及入口尚未自动提交或上传，迁移完整目录时应保留工作区。


## 2026-11-01 多设备同步续补

最新规则覆盖此前“隐藏云同步”和“同字段人工选择”的要求：手机/电脑默认本地同步，可选择并记住云同步；云端对所有用户只传记录和文件信息，不传图片/文件内容。工作电脑、手机、家庭电脑共用一个用户空间，当前已支持邮箱验证注册及密码登录；后台签发的每设备一次性接入码保留用于测试。新增下载 Range/ETag 续传、独立文件队列、传输期间元数据调度、已配对电脑地址发现及自动字段合并。不同客户/任务 ID 取并集，同字段按因果版本、毫秒修改时间和稳定 ID 自动决定，保留候选审计；独立订单号/唯一标签重名自动附短编号。

本轮源码 2.0.7+43、schema 20，新增编辑捕获毫秒时间，原数据和冻结重试保留；旧 build 42 是 schema 19，不能用旧包打开升级后的数据库。完整目录迁移要保留当前未提交修改与新增文件。开发、验收边界及三设备场景见 [本轮记录](docs/release/sync_multi_device_20261101.md)，已有官网的 Ubuntu 接入见 [部署说明](server/deploy/cloud_sync_20261101.md)。没有在真实服务器部署。

## 2026-11-01 双复盘方案续补

同一 2.0.7+43 工作区新增基础/航向两种复盘：首次选择，基础免费且保留旧答案与卡片；进阶可只读浏览示例、免费体验并保存。原创五步引导连接小实验、次日任务、结果回看与滚动七日校准。新答案使用独立字段，复用原同步与 schema 20，不覆盖 q1–q11。

详情与验收见 [复盘方案说明](docs/product/review_compass_20261101.md)。[收费建议](docs/product/monetization_20261101.md)只是建议；本轮没有支付、订阅、强制试用到期或对标签/文件夹/同步加收费限制。当前未提交、推送、打包或部署，迁移仍须保留完整工作区。

## 2026-11-01 邮箱注册登录续补

当前云同步新增手机/电脑邮箱密码登录，注册采用后台图形校验、六位邮箱验证码、设置并确认密码；临时设备空间可绑定邮箱保留原用户 ID。后台迁移到 `0003`，客户端仍 schema 20；云端不传文件内容。设备码测试入口继续保留。

发件配置位于被忽略的 `server/private/smtp.json`，必须单独安全迁移，不进入公开仓库或安装包。不要在迁移文档中粘贴凭据。新电脑只拉 Git 无法取得该配置。详情、配置及验证见 [邮箱记录](docs/release/email_cloud_auth_20261101.md)。未部署或打包；旧“邮箱登录未开发”的历史描述以本段及 AUTH-01 为准。
