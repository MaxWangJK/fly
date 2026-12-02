# Chrome Stage 6E 实施报告（进行中）

基准8bec5e5 / chrome6e-baseline-20261201；用户要求见chrome/STAGE_06E_REQUIREMENTS.md。原生产代码005debc，Schema26/Protocol1不变。真实Chrome/Profile操作仍暂停，不停止原服务、不改注册/凭据、不自动收费/发送、不推送/部署。

## M0 实际运行诊断

- [x] 只读CIM/注册确认Desktop与Service位于E:/workSpace/Windows-Dev，两者实际工件SHA256与6D最终构建一致，确认Desktop2.0.36+72/Service1.7.0。
- [x] 注册及运行Host仍在build/chrome-m1，独立只读ping只有protocol1/host_ready，无fileBridge或quickTools。不是“最新版文件不存在”，是原注册没有随新包切换。未启动Chrome、未修改原注册或停止原进程。
- [x] 源码证实Worker文件RPC先检查Host fileBridge=1；旧Host正是在这里被拒绝。另存在把响应校验失败统一显示为version_mismatch的问题，已分离invalid_response/host_update_required/service_update_required/scope_required。
- [ ] 无真实DOM诊断证据，不能确认用户真实WhatsApp拒绝原因。源码仅固定#main/header span和强制身份锚点；新增语义限定会话候选及标题后备定位，无锚点保留标题并仅允许临时可见文本预览，不建立业务上下文/保存/AI/Memory。

## M1 第一轮修复

- [x] Node26通过（1.52秒），新增语义候选、无身份锚点不发绑定token、脱敏结构计数、错误分类及Host版本字段测试；原同名/切页/精确documentId/旧上下文恢复保护保留。初轮23通过/2旧错误分类断言失败，改为新预期invalid_response后26通过，无业务断言删除。
- [x] 固定SDK格式化Host后analyze零问题（121秒）；首次普通权限格式化已完成但SDK工具日志写入被沙箱拒绝，随后授权运行正常。无依赖升级。
- [x] 独立M1修复包build/chrome-6e/Fly-Chrome-Extension-0.5.0-M1.zip（最终摘要需以重包证据为准）。保留public key和固定ID，不需卸载或清Profile；原Service1.7可用，文件仍须用户升级原旧Host；本包不声称可以仅靠扩展替换旧Host。
- [ ] 原生Chrome权限/DOM/临时预览UI实测、升级脚本与完整Windows尚未完成。本阶段继续M2–M7，不能将M1包标成6E最终交付。

运行证据：verification/chrome6e_runtime_baseline.json。真实Provider调用0。

## 用户提供的真实脱敏诊断

用户在本轮主动提供0.4.0/6d.3诊断：WhatsApp supported/siteGranted/adapterInitialized/handshakeReady为true，header/messageRegion/editor为true，state=platform_structure_changed且conversationAnchorFound=false；Service connected/1.7.0；Host fileBridge/quickTools为null。与本机只读Host ping一致。

这证实不是网站权限或Service连接失败；按6d.3源码可能为标题提取为空或稳定身份锚点缺失，旧诊断不能进一步区分，不能仅凭headerFound宣称真实标题读取成功。6e.1补具体rejection/结构计数与显示/正式绑定分层；真实修复效果仍需用户加载0.5.0再主动诊断/预览。

## M2 验证记录（持续补齐）

- [x] 可信授权、配套Host摘要/Chrome父进程校验、固定预设、逐请求签名元数据、旧手动模式兼容、禁用/撤销tombstone、Desktop简化及有限退避源码已接入原单一Service。
- [x] 首轮11通过/1迁移类型错误，修补后12通过；新增Windows凭据紧凑容量及真实OS Vault读回后14通过。Node28通过；初轮9项括号规范提示修正后analyze零问题17.3秒。新增真实loopback逐请求安装元数据/Origin/重放专项的最终结果另列。
- [x] 统一组件升级脚本对完整6D包443摘要预演通过，不操作实际注册；新版Host仅在Service声明browserTrustedClient时发送元数据，旧1.7手动配对保持兼容。
- [ ] 实际受信Chrome启动Host/自动连接及升级/回滚尚待隔离原生验收；当前原用户Host/Service/注册/Profile继续不动，不能将单元构造的Host元数据称为实际签名Chrome认证通过。

设计/限制见chrome/TRUSTED_CLIENT.md、AUTO_CONNECTION.md。Service源码版本1.8.0，Host1.1.0，数据库仍26，NativeProtocol仍1；未构建成最终交付，不把源码版本当当前用户运行版本。

### M2 最终本地检查点证据

- [x] 最新三文件专项15通过，12秒，日志chrome6e_m2_wire_fixed.log；包括8个Profile在真实Windows Vault写入/读回/精确key清理，真实加密HTTP读取同一数据库客户，逐请求Host元数据缺失/换摘要拒绝、Origin拒绝、重放拒绝、禁用后无法读取。
- [x] 新真实HTTP测试最初因夹具没有Content-Length被413拒绝，未放宽服务；第一次修补所在命令自动审批超时未执行，允许重试时尚未实际应用修改，故重复失败。单独落盘修改后15项全部通过，不把审批超时算测试结果。
- [x] Node28通过（1.15秒），含有限退避/显式恢复/隐藏不唤醒与并发去重；analyze零问题16.1秒。未因迁移授权而自动调用Provider。
- [x] 统一升级脚本完整旧包443文件WhatIf通过；另4种越界/ADS/绝对路径被实际拒绝，见verification/chrome6e_upgrade_preflight.json。真实注册未改，不冒称实际升级/回滚已验。
- [ ] 真实签名Chrome→Host→Service自动认证、服务/浏览器重启及端口变化的原生链路、实际稳定安装及回滚仍待M7。当前测试中的Host证明元数据为合成，不能当原生Chrome验收。

## M3 compact Copilot (2026-12-02)

- [x] Compact header/chat card/four tabs/current-site permission, advanced setup moved into Settings, safe shortcuts and primary analysis metadata loading.
- [x] Actual isolated Chrome rendering with synthetic transport: 3 viewport/theme/language combinations, 18 screenshots; identity, saved history, analysis preview/confirmation, result, Memory and reply interactions passed. No overflow or page errors. Narrow light and dark result screenshots inspected.
- [x] Browser test exposed ConnectionMonitor native timer receiver `Illegal invocation`; fixed wrappers, reran browser matrix and all 28 Node tests successfully. Earlier fixture timeout and missing chat_channels response are retained in working logs; final evidence is verification/chrome6e_copilot_ui.json.
- [ ] This is not actual WhatsApp/Provider/Native Host end-to-end verification. M4–M7 remain in progress.

## M4 browser behavior implementation (2026-12-02)

- [x] Opt-in startup Workspace with exact-URL reuse, serial startup deduplication, background by default; ordinary worker wake/install never opens it.
- [x] Per-tab site/permission/preferences checks; Facebook Feed excluded. Optional ISOLATED light shortcut reads no page content; persistent platform dismissal and explicit restore. No automatic sidePanel.open.
- [x] Node31 passed including startup concurrency, restored tab, no focus stealing, permission loss, platform dismissal, preference serialization and unknown keys. Actual isolated Chrome settings interactions plus original Copilot flow passed for three combinations (21 screenshots). A fixed-position settings panel could intercept its own gear when the header moved; anchored it below the header and reran successfully.
- [ ] Optional New Tab build variant and actual browser startup/native integration remain for M7; no claims of real account compatibility or signed Chrome chain yet.

## M5-A Workspace layout and local preferences (2026-12-02)

- [x] Dense six-card real projection overview; explicit layout editing with drag/keyboard ordering, visibility, sizes/reset and editable website bookmarks. No remote favicon service.
- [x] Dedicated principal-isolated Service settings routes, existing app_settings/schema26, versioned transaction/identical retry, scope/revision rechecks, safe URL validation, non-destructive invalid-layout fallback.
- [x] Frozen v1 scope set remains unchanged; v2 is explicit for new/migrated clients and adds only layout preferences. Tested old-v1 persistence across unrelated grant saves and explicit migration.
- [x] Isolated Chrome UI matrix: 3 combinations/9 screenshots, saving/reload/hide/reorder/bookmarks/conflict drafts and customer list passed. Backend suite initially rejected a new fixture's unsupported approve.name field; removed that fixture field without relaxing production validation. Subsequent 17-test joint run passed. First analyzer reported one unused import, removed; final rerun recorded separately.
- [ ] M5 business detail/write operations and M6/M7 are not complete; no final package or final whole-repository green claim.
- [x] M5-A最终专项17通过（20秒），包含真实隔离数据库重开/撤权/坏配置保留及v1/v2冻结预设；Node32通过；全项目analyze零问题17.9秒。没有访问原用户业务库或调用Provider。

## M5-B customer/task controlled workflows (2026-12-02)

- [x] Real Service fixed business detail/options and five-minute preview/commit operations, max64 plans, request reuse protection, copied plan fields, per-principal/grant/source version checks and durable original command receipts. No generic Desktop command channel.
- [x] Customer creation and narrow field editing; task creation/edit/date/completion via original business/repository rules. Protected fields, customer contacts/notes, finance, SQL/path/shell remain outside these projections/patches. Untouched long text is not overwritten by truncated UI content.
- [x] Full-width list -> responsive detail drawer -> review -> confirmed save, with retained list/query, failure drafts and duplicate-confirmation safety. Closed/no-longer-current UI does not redirect a changed object to another customer.
- [x] Joint database/domain/trust/actions suite23 passed (18 seconds), including duplicate receipts, stale source before/after preview, principal isolation, expired plans, actual completion timestamps and revoke. First command contained one nonexistent test filename; correct suite is p0_business_service_test.dart, rerun passed. Existing schema migration test emits Drift multiple-database debug warnings; these were not suppressed and are not proof of production concurrent writers.
- [x] Node33 passed; first analyze12 findings (11 brace infos and unused test import) corrected, final analyze zero issues11.6seconds. Isolated actual Chrome with synthetic Service: 3 sizes/themes, 15 screenshots; layout persistence/conflicts, customer review/save, task create/complete all passed with no overflow/page errors. Manual dark drawer inspection also fixed the old Grid style overriding dashboard.hidden, rerun asserts hidden dashboard.
- [ ] Orders/financial projection, richer follow-ups/channels/filters, transfer performance, final actual Native/Chrome integration and final full package remain pending. No Provider calls and no original Profile/registration/data changes.
