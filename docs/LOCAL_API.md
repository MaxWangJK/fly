## 当前版本补充（2026-12-07）

Service1.8.2 / Schema27，订单增加可空利润确认月份，桌面握手要求27；配套旧1.8.1后台会明确提示不兼容，不进行循环重启。升级前一致快照/恢复沿用既有流程；未修改认证、权限或浏览器scope。见CRM_ORDER_20261207_REPORT.md。

# Fly 本机 API v1

## Desktop自动备份（Service1.8.1）

- POST /internal/backup/automatic：仅已认证desktop身份，空JSON对象且无query。排队单个自动备份，不允许传入任意路径。重复请求返回当前进度，不重复启动工作。
- GET /v1/status：desktop增加automaticBackup.state及可选error（固定脱敏错误码），状态包括idle/queued/snapshot/files/succeeded/not_due/disabled/deferred/failed。无需高频轮询。
- GET /v1/health：features包含backup.background.v1；旧服务不具备能力时桌面提示升级后台，不回退为卡住界面的旧自动备份。
- 手动备份在自动备份进行中返回409 backup_running，停止/恢复遵守原维护锁，未向浏览器或业务token开放此能力。

## Chrome 6E / Service1.8.0

- Desktop专属POST /internal/browser/trust_enable（confirmed、hostSha256、migrateExisting）、trust_disable（confirmed）、trust_restore（confirmed、id）；list返回trustedAutoEnabled及revokedTrustedClients。原手动配对不替换。
- 发现声明browserTrustedClient=1；新Host1.1.0仅对该能力发送签名data.host={trustedClient:1,hostSha256,nativeHostVersion,chromeParentVerified}。status可按明确策略创建固定预设；所有自动授权业务请求须再次校验host及当前策略，sealed正文/nonce/HMAC/loopback保持。
- 冻结预设不自动涵盖新高风险scope；Provider出站/预算/确认不被替代。Schema26/Protocol1不变，详见chrome/TRUSTED_CLIENT.md。
- POST /v1/browser/workspace的固定view增加prefs/prefs_save、business_options/business_detail/business_preview/business_commit、desktop_files_open；由Host验证固定参数及请求大小，Service复验principal/grant与对象版本。偏好带expectedVersion，业务提交只引用短时预览并明确confirmed，原事务/幂等回执复用。
- business对象仅customers/tasks/orders，固定字段白名单。订单仅创建PI/状态、更新状态/交期；财务为独立orders.financial.read只读原公式投影，不允许金额/付款/成本写入。原V1/V2客户端不静默得到V3权限。
- Desktop专属POST /internal/browser/register-desktop只登记当前完整安装的fly.exe及摘要到OS Vault；浏览器固定desktop_files_open需要files.list，既不接受路径或Shell，也不加载文件正文。
- 隔离真实Chrome/Native/Service及实际任务落库已验；最终工件/完整结果见P1_STAGE_06E_REPORT.md。


## Chrome 6D / Service1.7.0

- [x] 原/v1/browser/workspace、chat、files、tools签名加密和Protocol1保持；status/pair新增serviceVersion及chatPlatforms。发现browserPlatforms=1。原Host可透传字段，旧WhatsApp请求继续兼容。
- [x] 绑定/聊天顶层可选platform，文件target、Quick/Actions context携带严格平台值；chat_channels返回当前客户有效绑定渠道，chat_sources显式1–3来源并复验每条所属平台/绑定。缺能力拒绝新渠道。
- [x] tools固定screenshots.begin/chunk/save/cancel：begin传requestId/name/size/checksum/confirmed及folderId或customerId+target；target为platform/account/conversation/bindingVersion。chunk每块≤16384字节Base64及SHA256/顺序offset；save须再次confirmed。files.screenshots.write独立默认关闭，客户还需customers.read/chat.bindings.read。上限7MiB，内存TTL5分钟，幂等回执及同事务索引。无通用路径/SQL、AI调用或任意文件写入。


## Chrome 6C / Service1.6.0 / schema26

- [x] Protocol1保留；发现能力browserFiles=1/browserTools=1，Host协商fileBridge=1/quickTools=1。不具备新能力的旧Service明确version_mismatch，不能向旧通道猜测发送。
- [x] POST /v1/browser/files：签名、实例、nonce、AES-GCM，与原workspace/chat一致；解密包为 `{view,payload}`，固定list/folders/metadata/thumbnail/favorites/recent/favorite及transfer_create/status/read/pause/resume/cancel/complete。正文和客户关联权限独立，禁止任意路径。
- [x] POST /v1/browser/tools：同认证和加密、同32KB输入/40KB清晰响应/64KiB原生帧，固定ai.*、phrases.*、actions.*、media.*；详见chrome/QUICK_TRANSLATE、QUICK_PHRASES、QUICK_ACTIONS、VOICE_AND_VISION。无通用内部API代理或SQL权限。
- [x] actions预览5分钟，业务写入另有独立scope、用户明确确认、principal/客户绑定/对象版本/来源与授权复验，固定命令及持久UUID/预览回执；AI不能执行这些用户操作。原Desktop Action Center确认契约不变。
- [x] 文件原始块16KiB、最大256MiB、同时活动2个；媒体导入最大7MiB/单活动上传、原格式/时长校验，无录音/自动媒体抓取。费用未知仍为null，取消不承诺免计费。
- [x] 连续认证nonce窗口有界8192项，完整有效时间窗内不提前逐出；重复nonce拒绝，容量满429→Host busy，不返回业务数据。文件可有界重试，模型请求不能自动重试。

## Chrome 6B

- [x] Service1.5.0/schema26，Protocol1新增受限chat操作与Host能力协商。浏览器不使用desktop token或兼容SQL通道。
- [x] POST /v1/browser/chat沿用实例/时间窗/nonce/HMAC及AES-GCM。解密包为 `{view,account,conversation,bindingVersion,payload}`；客户由真实绑定核实，不接受任意SQL、对象范围或路径。

|view|用途|
|---|---|
|history_status / history_messages|真实数量/双检查点/有界消息页|
|history_save / history_delete|确认后幂等保存/本地删除及重导入抑制|
|analysis_models / analysis_preview / analysis_start|已配置模型/出站预览/确认后异步JobID|
|analysis_job / analysis_history / analysis_cancel / analysis_delete|原会话结果/本机历史/取消/删除|
|chat_memories / chat_memory_update / chat_customer|绑定客户的分页记忆/来源/审核及基础档案|

- [x] 新scope独立授权；Provider/HTTPS地址业务授权仍由桌面设置。固定chat_error代码不回显正文/凭据；批次≤24KB/原生帧≤64KiB，响应超限明确拒绝，缩小分页。
- [x] analysis_start只返回异步jobId/status；相同有效范围的并发确认返回同一Job，不等待模型结束。requestId持久幂等，重用ID更改previewId或确认参数会被拒绝；强制重分析也需要新的明确预览。
- [x] Desktop internal/browser/reject补充拒绝，list含发现状态；原配对命名/凭据保持。详见chrome/NATIVE_MESSAGING.md与CLIENT_AUTHORIZATION.md。

## 第五阶段工作流接口

Service1.3.0 / schema25 / ai.business.workflow.v1；configuration返回businessWorkflowVersion。全为原desktop身份，拒绝business token、Origin、未认证请求。默认仅loopback，不提供模型调用写入工具；原返回包裹/错误和请求上限继续适用。

| 方法 | `/v1/ai/`下路径 | 实际用途 |
| --- | --- | --- |
| GET | workflows/catalog | 场景/版本/任务/结构与人工确认要求 |
| GET | workflows/dashboard | 有限本地任务/客户/目标及今日计划，零模型调用 |
| POST | workflows/preview | workflowType/provider/baseUrl/model/question/object/from/to/language/style/useMemory及排除；返回实际预览、增量说明、cached/active和预计0/1请求 |
| POST | workflows/start | workflowPreview/requestId/confirmed/confirmBudget；同ID幂等、同范围活动防重，有效已有结果优先复用，force需另预览确认 |
| POST | workflows/history | offset/可选workflowType/objectId，本地每页20项 |
| GET | workflows/results/{jobId} | 分析/行动、实际关联任务状态、来源有效性与本机写许可 |
| GET/PUT | workflows/configuration | taskWritesEnabled默认false及本地候选权重/联系间隔；不是Provider写权限 |
| POST | workflows/actions/preview | jobId/actionId/expectedVersion/可选编辑draft，返回绑定实际草稿的2分钟令牌 |
| POST | workflows/actions/mutate | commandId/jobId/actionId/expectedVersion/operation/confirmed/approvalPreview；execute/reject/cancel/feedback/experience，不能任意写表 |
| POST | workflows/annotate | commandId/jobId/expectedVersion/action(review、reply或experience)/text/confirmed/可选acknowledgeHistorical |
| POST | workflows/glossary/list | offset/query，本机分页术语 |
| POST | workflows/glossary/mutate | commandId/action/create-edit-delete/term或id/expectedVersion/confirmed，复用企业记忆 |

任务draft仅title/description/priority(low-medium-high)/dueDate(YYYY-MM-DD或null)/expectedOutcome/completionCriteria。真实关联客户/行动ID及执行状态由服务生成；不能由模型提供。任务仍在原收集箱，客户关联保存在行动/任务说明，非新增客户外键。错误如WORKFLOW_ALREADY_RUNNING、WORKFLOW_ACTION_STALE、WORKFLOW_WRITE_PERMISSION_REQUIRED、WORKFLOW_APPROVAL_EXPIRED、INVALID_WORKFLOW_OUTPUT均不自动重试。

实现/来源与限制详见[工作流](AI_BUSINESS_WORKFLOWS.md)、[行动中心](AI_ACTION_CENTER.md)、[阶段报告](P1_STAGE_05_REPORT.md)。第六阶段需要独立身份与原生桥接，不能直接使用本节desktop凭据或SQL兼容通道。

## 第四阶段记忆接口

当前Service1.2.0、schema25、feature `ai.memory.v1`、AI configuration的memoryAccessVersion为1。下表全部属于原desktop专属认证范围，不给模型/business token/网页。返回包裹/错误格式仍沿用本文件；不接受URL秘密、任意SQL或任意文件路径。

| 方法 | /v1/ai/ 下路径 | 输入/职责 |
| --- | --- | --- |
| GET/PUT | memory/configuration | enabled、updateOnUse；GET另返回本地identity |
| POST | memory/subjects | kind=customer/product、query；限50个ID/名称供人工选择 |
| POST | memory/list | type/subjectType/subjectId/confirmation/lifecycle/query/limit(1–50)/offset；当前身份分页 |
| GET | memory/items/:id | 当前内容、来源、修订及有效性 |
| POST | memory/mutate | commandId、action；旧项id/expectedVersion；新建/编辑draft，删除/解决冲突另需confirmed |
| POST | memory/clear | commandId、subjectType/subjectId、可选type、confirmed；每批最多500，按remaining继续 |
| POST | memory/preview | provider/baseUrl/model、question、type/subjectType/subjectId、calls或既有businessPreview/analysisId，mode=smart/force、purpose=extract/summary、排除项 |
| POST | memory/preferences | provider/baseUrl、question、excludedMemories；仅主动表达偏好预览 |
| POST | memory/state | subjectType/subjectId；最近8个范围及10个任务、本机变化核验，不调用上游 |
| GET | memory/metrics | 实际本地读取/命中/无变化检查及已登记作业/Token；未知费用保持未知 |

人工draft：type为user/enterprise/customer/product/work/experience；subjectType为user/enterprise/customer/product，subjectId必须匹配本地身份或真实业务ID；semanticKey为稳定事项，title/content/knowledgeType及可选validUntil/permissions。修改动作含confirm/reject/lock/unlock/pin/unpin/archive/stale/restore/edit/delete/resolve。resolve携带所有其他冲突项的id/version，不能凭模型自报确认。

preview只做本地查询，返回memoryPreview、实际records/memories、bytes、截断/无变化/复用提示；主动生成仍用既有POST requests（requestId、task、memoryPreview、精确接收方consent、stream）。memoryContext用于普通表达偏好且不能同时附带业务预览/聊天历史/附件。返回的预览ID有效5分钟、最多保留16个。未知字段、过期/改动来源、撤销权限、错误对象或并发版本均拒绝；错误文案在原ai_client映射。

更细的预算、依赖及失败规则见[提取](AI_MEMORY_EXTRACTION.md)、[增量](AI_INCREMENTAL_ANALYSIS.md)、[缓存](AI_ANALYSIS_CACHE.md)。以下schema24段落是历史。

P0第三阶段扩展：Service1.1.0保留protocol1/schema24；GET status/version/health新增features，AI configuration新增businessAccessVersion。业务只读、范围预览、权限和分析历史全部在desktop专属/v1/ai/business下，详见[完整工具与输入输出](AI_BUSINESS_TOOLS.md)。不向business身份或AI开放desktop SQL通道，未知能力需要提示升级重启，不能静默假设同schema已支持新API。

- [x] schema24增加 `/v1/ai/`，仅desktop身份，见[AI接口](AI_PROVIDER_DESIGN.md)。AI输入附件上传允许10MiB JSON，其他请求1MiB。
- [x] `POST /v1/customers/query`、`POST /v1/tasks/query`提供原UI受控筛选/分页，无SQL参数。
- [x] `GET /internal/integrity`仅desktop，检查完整性及外键；维护不能绕过活动AI和其他窗口保护。

只接受经过认证的 loopback HTTP。端口由发现文件获得，不写死；密钥只能从 OS 凭据库读取。禁止 URL token、跨站 Origin（包括 null）、浏览器 Fetch 标头、错误 Host 和未授权的本机访问。无 CORS 授权，无任意 SQL/文件路径公共接口。

所有响应为 JSON：成功 `{"data": ...}`；失败 `{"error":{"code":"..."}}`。错误没有客户正文、SQL、密钥或堆栈。请求体最多 1 MiB，最多 24 个正在处理请求，JSON 与字段/引用/版本均校验。

| 方法 | 路径 | 作用 |
| --- | --- | --- |
| GET | `/v1/health` | 已认证健康信息 |
| GET | `/v1/version` | 服务/协议/schema |
| GET | `/v1/status` | ready/maintenance、启动时间、PID、桌面连接数 |
| GET | `/v1/customers?offset=0&limit=100` | 未删除客户列表；limit 1–500 |
| GET | `/v1/customers/{id}` | 单个未删除客户 |
| POST | `/v1/customers` | name、country、categoryId、statusId、source 创建 |
| PUT | `/v1/customers/{id}` | 完整客户 DTO；version 为期望旧版本 |
| GET | `/v1/tasks?offset=0&limit=100` | 未删除任务列表 |
| GET | `/v1/tasks/{id}` | 单个未删除任务 |
| POST | `/v1/tasks` | title、description、listId、dueDate、importance、urgency 创建 |
| PUT | `/v1/tasks/{id}` | 完整任务 DTO；version 为期望旧版本 |
| WebSocket | `/v1/events` | process-local sequence 与表名；无业务正文 |

POST/PUT 使用 `Idempotency-Key` UUID。相同命令及相同内容返回已提交结果；相同命令不同内容为 409；过期 version 为 409。业务写入、outbox 和命令回执在同一事务。字段名未知、引用无效、类型错误为 422；未认证 401；跨站等拒绝 403；不存在 404；维护中 503。

客户端先 GET 最新对象，在保留完整 DTO 的基础上修改，再 PUT。保留现有时间格式（本地日期不强制变成 UTC）、整数/枚举语义和既有 ID。客户端不得更改创建时间或用 PUT 绕过软删除确认。接口目前没有客户/任务删除命令。

示例（在原生受信任客户端中调用，不将 token 打印到终端或放进命令行）：

```dart
final client = await ServiceClient.connect(dataRoot, launch: false);
final page = await client.request('GET', '/v1/tasks?limit=100');
final created = await client.command('tasks', {'title': 'Contact customer'});
await client.command('tasks', {...created, 'description': 'Confirm delivery'}, id: created['id'] as String);
client.dispose();
```

`/internal/desktop-db`、`/internal/backup`、`/internal/stop` 属于独立 desktop 凭据。前者是固定版本的原生兼容协议，有原始数据库权限，绝不能授权给 business 身份/浏览器/AI。backup 不接受任意目录，使用已有设置；维护时须关闭所有桌面 DB 连接。stop 是正常退出，不是强杀。

事件序号只在当前进程有效，重连后应重新查询；目前没有永久事件日志、断线游标或跨设备消息系统。没有产品、复盘、AI 等空路由。

## 6E Workspace local routes

`workspace_preferences` / `workspace_preferences_save` use `workspace.preferences.read/write`, principal-isolated app_settings, expectedVersion and safe widgets/HTTP(S) bookmarks. An identical retry is idempotent; malformed saved configuration is kept and a default is returned until an explicit save.

`business_detail` / `business_options` / `business_preview` / `business_commit` use `workspace.business.read` plus per-kind read/create/update scopes. Only customers/tasks are implemented at this checkpoint. The original controlled command service owns validation, references, versions, transactions and durable receipts. A commit takes only a short-lived preview token and explicit confirmation; it does not accept arbitrary command names or fields. Native/loopback encryption, Host identity checks and the trusted-page allowlist are unchanged. Family finance, SQL, secrets and arbitrary file paths remain excluded. Customer contact fields and notes are excluded from these new projections.
