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

## 当前客户/订单修订（2026-12-07）

Schema27、Service1.8.2：新增可空利润确认月份，经既有订单仓储和Service单一executor事务保存，订单字段进入原同步outbox。首页按确认月与现有财务公式统计，不以订单日期认定收款利润；不自动生成收款记录。客户/订单导航和完成反馈仅调整表现层。见CRM_ORDER_20261207_REPORT.md。

# Fly 架构审查与目标架构

## Chrome 6E（2026-12-02，最终验收见P1_STAGE_06E_REPORT）

- [x] 插件文件库/内存传输暂停。插件只提供显式桌面文件库入口，不下载/预载业务附件到浏览器。
- [x] 可信Desktop经认证接口登记当前安装，Service使用固定动作唤起该安装，浏览器不指定路径或参数。原文件模块发起系统拖拽。
- [x] Windows原窗口临时紧凑置顶、DPI及工作区约束、退出恢复；同一安装复用现有窗口，保留编辑界面。原生平台拖放仍待用户实测。
- [x] Trusted Client/preset3、Workspace偏好与客户/任务/订单预览确认，复用单Service/executor/业务仓储和原财务公式。Schema26/Protocol1不变，版本2.0.37+73/0.5.1/1.8.0/Host1.1.0。
- [x] 隔离真实Chrome/Native/Service自动连接、任务落库及重开连接已验；真实平台账号、原Profile与macOS未验。下方6D及更早记录为历史。
- [x] 最终交付源码5df591e；913通过/3环境跳过/零失败、analyze零问题、Node38，Windows455文件及两个独立扩展各41文件逐项核验。原生Profile实测窗口复用/临时置顶/普通及最大化恢复（DPI96）；完整证据见P1_STAGE_06E_REPORT.md。不推送/部署，不自动进入Stage7。

## Chrome 6D 当前实现（2026-12-01）

- [x] 逐站optional权限/ISOLATED可诊断运行时，严格四平台上下文及人工导入；旧WhatsApp兼容，同一原Service/executor/聊天七表、Memory/Job/Usage、文件和业务行动复用。新接口不暴露SQL/任意路径。
- [x] Service1.7.0 / Desktop2.0.36+72 / Extension0.4.0，Schema26/Protocol1与固定身份不变。screenshots.*复用受控Native tools和ManagedFileStorage/Repository，独立默认关闭scope，无AI上传。
- [x] 生产检查点005debc；Memory复验当前来源客户/绑定版本，同名会话需公开DOM锚点，精确documentId注入后再握手；文件15分钟有效推进空闲期限及1小时硬上限。完整Windows443文件和独立扩展33文件与源码核验，测试闭环及资源证据见阶段报告。
- [ ] 原生Chrome和真实平台按用户要求暂停，注入关闭。文件吞吐优化保留到6E，本轮只测量，不降低每块安全检查。以P1_STAGE_06D_REPORT.md为准，以下旧阶段停止边界已被6D授权覆盖。


## Chrome 6C（2026-11-30）

- [x] Desktop2.0.35+71 / Extension0.3.0 / Service1.6.0，继续Protocol1、Schema26和固定扩展/Host身份。下方6B及更早章节为历史。
- [x] 同一Service/executor增加BrowserFileService与BrowserTools（Quick AI、Phrases、Actions、Media），沿用原文件索引、客户/任务Repository、AiCore/Job/Usage/Memory和原生签名加密通道，无第二套数据库/模型客户端或依赖。
- [x] 文件为受控元数据/真实缓存缩略图/私有快照及16KiB分块，不向Chrome发路径/SQL；共享FilePicker、用户下载与手动加附件，不冒称发送完成。快捷AI默认无业务上下文，单次明确出站；浏览器人工行动与原Desktop AI Action Center权限独立。
- [x] 原生分块暴露旧512 nonce容量问题，改8192有界完整时间窗，重放仍拒绝，429繁忙与断连分开。正式AOT链路和完整文件矩阵以6C报告/证据为准，不把6B工件或UI夹具当新验收。
- [ ] 网页截图保存、真实平台注入/模型质量/macOS未验证或未实现项保留。结束停在6C，不进入6D、不推送/部署。

## Chrome 6A-R / 6B（2026-11-30）

- [x] 保留6A源码于1f486e4；Service1.5.0/schema26增加聊天仓储、受限门面及ChatAnalysis。Protocol1、固定扩展ID/Host和原OS凭据保持。
- [x] 可信扩展页→worker→Native Host→签名/加密loopback→原唯一executor。复用AiCore/Provider/Job/Usage/Memory，不新增CRM、SQL外部接口或调度器。
- [x] 独立双检查点、主动选择/导入、事务去重/修订、来源/权限重验、有界增量及候选/草稿审核；详见chrome/CHAT_DATA_MODEL.md及chrome/CHAT_INCREMENTAL_ANALYSIS.md。
- [ ] 真实Chrome注册/WhatsApp账号/macOS未验，实际范围见P1_STAGE_06B_REPORT.md。

## UI 2.0 Jade & Ink（2026-11-29）

- [x] 保留唯一ThemeExtension和原业务Repository，新增自适应主从、受控UI比例偏好、手机独立行、惰性队列、局部动画/真实停靠Sheet。UI偏好仍在appSettings JSON，未迁移schema、未增加服务/依赖；Schema25/Service1.3.0及业务、AI、权限、财务/同步契约保持。
- [x] 具体源码、证据、回滚和平台限制见[UI2报告](P1_5_UI_V2_REPORT.md)。
- [ ] 干净安装、真机/读屏/DPI及macOS/iOS仍需后续实际验证。

## P1.5 表现层升级（2026-11-28）

- [x] Calm设计令牌、响应式壳层、共享组件及原业务页面交互；仅UI偏好沿用appSettings，无数据库迁移。schema25、Service1.3.0、原业务Repository和财务/AI/同步契约保持。
- [x] 固定系统文案与带参数模板在表现层本地化；业务正文、记忆和模型输出不自动翻译。窗口/列宽/密度与会话内选择不构成第二套业务存储。
- [x] 实际代码与验证范围见[UI阶段报告](P1_5_UI_REDESIGN_REPORT.md)；逻辑尺寸、文字缩放、隐藏Profile与原生平台验收分别记录，不相互替代。

## 当前 P1 第五阶段（2026-11-26）

- [x] 在同一Dart Service/executor中增加BusinessWorkflowEngine/ActionCenter/Glossary，UI只调用原desktop认证API。Service1.3.0、API v1、schema25、ai.business.workflow.v1；下方前四阶段为历史记录。
- [x] 工作流复用AiCore/Provider/Job/Usage、24工具与MemoryEngine；单次模型给严格结构草稿，人工确认后的有限任务创建走原业务命令并与行动回执同事务。无微服务、向量库、新数据库或依赖。
- [x] 原首页/客户/任务/复盘入口共用面板；本地工作台、历史/有效缓存不收费，同范围活动请求防重复。保守追加跟进增量及当前时间/来源/权限重检，不将历史摘要当新事实。
- [x] 最终全量794通过/3跳过/零失败、analyze零问题；Windows完整目录与配套175文件及便携ZIP验证通过。未验证平台以[第五阶段报告](P1_STAGE_05_REPORT.md)为准；不因本地接口存在自动开始第六阶段浏览器。

## 当前 P0 第四阶段

- [x] Windows实施与验收于2026-11-26完成：生产源码f338f46，全量763通过/3跳过/零失败，analyze无问题；真实DeepSeek五次有界请求及完整Windows验证构建通过。Mac与其他Provider真实调用未验证，本阶段结束后停止。

UI（全局/客户/助手）→原desktop认证AI API→MemoryEngine/MemoryService→MemoryRepository→原唯一Drift executor。提取仍由AiCore调度原Provider、job、取消和用量账本；没有新进程、消息队列或向量库。schema25的五张记忆表只存本机，不进入旧LAN同步白名单。详见[记忆设计](MEMORY_DESIGN.md)、[存储](AI_MEMORY_STORAGE.md)、[报告](P0_STAGE_04_REPORT.md)。

来源和已用记忆ID/版本是依赖图；查询范围是显式、分页、有界的。一次24KB预算合并业务数据、必要记忆及选定历史分析，不附加无限“长期记忆提示词”。普通聊天不默认访问记忆，表达偏好需主动预览授权；新摘要继承旧记忆权限。变更通知只做本机提示，不后台调用收费API。

下方第一至第三阶段边界是历史；当前Service1.2.0、schema25。

## 当前 P0 第三阶段（2026-11-25）

- [x] 在原Dart Service中增加受控业务只读投影、24个工具及严格参数校验；同一executor，不授予模型SQL/路径/写权限。见[业务访问](AI_BUSINESS_ACCESS.md)。
- [x] 普通/业务/指定对象三模式，权限按Provider和地址隔离；本地规则、可选JSON意图解析与手动范围，预览、预算、出站重检和来源指纹。没有自主工具循环。
- [x] schema24原位复用：business.v1设置和jobs.options_json.business版本化元数据，未改原业务表；备份恢复仍走原维护边界。
- [x] 全量727通过/3跳过、追加专项、Windows构建及6次DeepSeek真实调用的范围见[第三阶段报告](P0_STAGE_03_REPORT.md)；真实客户用隔离快照、源库不变。新配置默认用户登录启动/关窗保留，仍可停用。Mac不由Windows测试代验。下方第二阶段边界为历史。

## 当前 P0 第二阶段（2026-11-25）

- [x] 正式Dart Service内增加Fly AI Core；UI → 认证AI API → AiCore → 选定Provider，存储复用同一executor，无官方AI网关/新微服务。
- [x] schema24六张本地AI表及受管附件，不进入旧Sync白名单；OS密钥不进业务备份，原业务ID与家庭财务私有边界保留。
- [x] 三家文本/流式、双视觉/ASR与非实时合成，能力/授权/费用检查、设置和助手。见[Provider设计](AI_PROVIDER_DESIGN.md)。没有自动业务检索、工具执行或长期记忆。
- [x] DeepSeek短文本真实链路4项、模型列举、幂等/重连持久化通过。
- [ ] 其他Provider/账单、macOS及负载未验证；最终结果见[第二阶段报告](P0_STAGE_02_REPORT.md)。下方为第一阶段与初始审查历史。

## P0 第一阶段实施更新

2026-11-24：正式入口 `bin/fly_service.dart`，独立Dart AOT用户进程，随机loopback HTTP。继续复用本地Drift/SQLite，schema22。原源码和生成文件保持原位，仅分离Flutter默认连接适配器；此前建议的整包搬迁没有执行。

桌面客户/任务列表、单条读取、创建/保存走JSON业务API；其他旧操作通过只有desktop身份可用的固定版本Drift兼容通道共享同一executor。该通道不向浏览器/AI提供。根目录锁和SQLite独占连接一起协调写入；维护保存草稿、关闭UI客户端并排空写入，迁移/恢复停止Service并持维护锁。

OS凭据与无密钥发现文件分离，校验本机身份/Host/Origin和版本；事件只含序号/表名。第一阶段登录启动与关窗后台保留原默认关闭；2026-11-25用户明确授权后，新配置默认开启，保留旧显式设置和手动停止入口。旧匿名统计默认停用，新装LAN不再自动监听，用户在同步设置主动开启。没有新增官方业务上传。

真实Windows helper与Flutter桌面的客户/任务、备份、关闭客户端后重开复用已有端到端测试；全量、构建和macOS状态见[阶段报告](P0_STAGE_01_REPORT.md)。下方审查章节是历史基准，不能把旧的“尚无业务API”描述当作当前源码状态。

日期：2026-11-24。现状以当前工作区代码为准，目标以本次Local-first/BYOK/BYOS约束为准。本文是渐进演进设计，不是立即迁移全项目的指令。执行与验收状态见[任务清单](DEVELOPMENT_TASKS.md)。

## 1. 当前目录与技术栈

```text
lib/
  main.dart                       数据目录选择、数据库实例与运行时装配
  app/                            GoRouter、桌面/手机壳、设置、后台空闲调度
  core/database/                  Drift 53张声明表、schema21及历次迁移
  core/storage/                   根目录、文件摘要缓存
  core/analytics/; core/updates/   匿名安装/日活与版本更新（官方HTTP）
  features/                       14个领域，通常分domain/data/presentation
  shared/                         附件、备份、通知、搜索、导出、授权、主题
android/; ios/; windows/; macos/   Flutter平台壳与原生扩展通道
server/                         旧FastAPI同步/账户后台、PostgreSQL、Alembic0005
web/                            PHP官网、SQLite订单/授权基础；支付关闭
license_tools/                  签发/私有身份/免安装内部发码工具
assets/; book_sources/           媒体、书籍素材；不把私有配置发布
test/; scripts/; installer/      客户端测试、构建脚本、Inno Setup
docs/; dist/; private_symbols/   公开资料；忽略的成品和混淆符号
fly-foreign-trade-book/          既有独立书稿，自己的AGENTS约束，不纳入本轮
```

- [x] 确认SDK记录：Flutter3.47.7 / Dart3.13.5，根包`pubspec.yaml`约束`^3.13.2`，版本字段2.0.32+68；不升级SDK/锁文件。
- [x] 确认Riverpod2.x依赖注入、GoRouter18、Drift2.x/SQLite、file_selector/path_provider、flutter_secure_storage、cryptography/crypto、WebView、video_player/fvp等现有依赖；版本上限不是已解析版本，解析清单另存审查证据。
- [x] 确认原生能力包含Android存储/相机、iOS媒体格式转换、Windows媒体及授权通道；存在工程不等于macOS/iOS已实测。
- [x] 确认Python服务采用FastAPI、SQLAlchemy2、psycopg、Alembic、Argon2/JWT；官网为独立PHP而非Flutter Web。

## 2. 现有模块与数据链

主要实现位置与功能：

| 模块 | 可直接复用的代码 | 当前边界 |
| --- | --- | --- |
| 客户 | `features/customers/domain`、`DriftCustomerRepository`、Excel导入 | 客户级别/状态/来源/联系人/跟进/备注/自定义字段；不是AI记忆 |
| 订单 | `DriftOrderRepository`、`FinancialAttachmentService` | PI/生产/工厂/产品/收款/成本/多附件；当前授权在本机UI流程，没有外部调用权限层 |
| 任务/日历/四象限 | `TaskRepository`、`DriftTaskRepository`、日期范围/排序领域 | 同一任务多投影，不复制为三个来源 |
| 复盘/聚焦 | `DailyReviewRepository`、`ReviewProgramRepository`、`DashboardFocusRepository` | 经典/引导复盘、历史与卡片保留；AI分析不能覆盖原答案 |
| 家庭财务 | `FamilyFinanceRepository`与整数金额领域 | 默认隐藏、桌面本机私有；禁止默认为AI/同步上下文 |
| 文件/媒体 | `ManagedFileRepository/Storage`、目录/批处理、续传/摘要缓存、MediaImportService | 图像/视频内置，文档走系统；不同附件存储兼容需保持 |
| 装柜 | `SectionPackingEngine`、几何/摆放领域和方案仓储 | 整数尺寸、人工溢出摆放与剩余区域；可复用纯Dart算法 |
| 资料库/笔记 | 文档编解码、书包验证、HTML清洗/CSP、阅读状态 | 默认隐藏，旧笔记保留；不能因为新Academy丢数据 |
| 同步 | outbox、版本/字段合并、WebSocket、传输队列/分块/续传 | 与当前AppDatabase有直接依赖，不是独立业务服务 |
| 备份/目录 | FlyDataRootService、FlyBackupService、LibraryBackupStore | 已有迁移、快照、预恢复备份与对象库，先加锁/边界而非重写 |
| 授权/官网 | LocalLicenseService、现有签发工具、PHP订单/设备授权 | Ed25519与机器码复用，免费/高级权益及支付未闭环 |

当前调用示例：客户页→Riverpod CustomerRepository→Drift写入→同SQLite语句触发sync_outbox→SyncEngine→LAN对端；UI流订阅表更新。目录选择由`main.dart`创建`AppDatabase.atDataRoot`并覆盖`databaseProvider`。默认provider位于任务presentation层，形成跨模块依赖倒置问题。

## 3. 审查发现与必须改造项

| 优先 | 代码事实 | 必须改造的原因 / 可回滚方式 |
| --- | --- | --- |
| P0 | `core/database/app_database.dart`导入Flutter目录插件，`task_providers.dart`持有全局DB provider | 独立Dart不能直接链接Flutter UI/插件。抽离连接工厂和装配，再迁移单个仓储；保留旧入口开关 |
| P0 | 设置/多个presentation直接使用数据库；仓储能被任意同进程代码调用 | 尚不满足统一受控业务接口。新外部入口只用应用服务，逐域迁移UI；不能把DB对象暴露给Chrome/AI |
| P0 | LAN桌面默认启动、`HttpServer.bind(anyIPv4)`、HTTP bearer、无浏览器Origin/Host门禁 | 新Service默认回环、LAN另行授权，先保持旧同步兼容并安排迁移；不能直接复用公网可达监听器 |
| P0 | 旧server有`SyncRecord/Change/Conflict/FileBlob`和业务API；客户端云入口隐藏 | 隐藏UI不等于官方服务器不收数据。正式服务须拒绝业务路径，迁出/导出历史数据后再处理保留政策；不删生产库 |
| P0 | 全局搜索读取多领域列表，在Dart做匹配 | 不能直接作为大规模记忆检索。增加本机可重建全文索引及授权过滤；原搜索保留回退 |
| P0 | 有安全token存储，无AI Key/权限/确认票据/作业结果模型 | 添加独立命名空间与受控出站，禁止沿用云token冒充BYOK |
| P0 | 数据目录迁移复制/WAL sidecar、备份/恢复可能另开连接 | 独立服务后必须统一维护锁、停写、checkpoint/快照、一致文件清单；不能两个进程同时迁移或升级 |
| P0 | 默认匿名统计、备份错误打印原异常、旧附件路径拼接实现不统一 | 新出站白名单/脱敏/文件根目录与符号链接校验需要补齐；不把源码搜索等同完整安全审计 |
| P2 | Android请求MANAGE_EXTERNAL_STORAGE；macOS启用Sandbox+网络服务 | 商店权限、用户选择文件夹、书签与扩展容器需专项评估，不能承诺直接上架 |
| P3 | 本地授权不消费全部sku/modules字段，测试构建门禁关闭 | 不能把现有发码器视为可销售的权益系统；先兼容后追加能力检查 |

## 4. Fly Service技术选择（ADR-001）

- [x] **本轮设计选择**：Dart独立用户进程，协议JSON/HTTP回环，浏览器首选Native Messaging桥接；本机SQLite继续Drift。该项是设计决策，不等于服务接管已完成。
- [ ] 先建立无Flutter依赖的`packages/fly_service`运行边界；再按需抽`fly_contracts`、`fly_domain`、`fly_data`，不一次性移动全部目录。
- [ ] HTTP业务路由复杂后再评估shelf（BSD-3-Clause）；最小健康检查使用dart:io，不新增依赖。
- [ ] Provider适配先Dart原生HTTP/成熟官方API；如果将来确有Python专属能力，使用有版本协议的可选worker，不能让worker开同一个业务库。

| 备选 | 优势 | 本轮结论 |
| --- | --- | --- |
| Dart本地进程 | 复用金额/摆放/合并等领域逻辑，可AOT，无需给桌面捆Python | 采用；先处理Flutter耦合与插件凭据桥接 |
| Python/FastAPI本地服务 | 现有后台经验、AI生态 | 不作为首选本地权威库，避免两套迁移/规则；旧server不迁入官方业务路径 |
| Rust本地服务 | 体积和系统集成潜力 | 不增加第三语言和全量重写成本；只在有测量瓶颈时评估原生模块 |
| App内isolate | 当前改动最小 | 过渡可用；不能独立于UI生命周期服务浏览器，不是最终Service |

```mermaid
flowchart LR
  D[Fly Desktop] --> G[受控应用接口]
  C[Chrome扩展] --> N[Native Messaging桥接]
  N --> G
  G --> R[业务规则与仓储]
  R --> DB[(用户本机SQLite)]
  G --> F[文件/备份/增量同步]
  G --> A[AI作业与授权上下文]
  A --> K[OS凭据桥接]
  A --> P[用户选择的AI API]
  F --> S[用户磁盘/授权Drive]
  D --> O[官方官网/授权/支付/更新]
```

官方服务不在G/DB/A/S路径中。图是目标架构；当前Desktop仍直接使用仓储，第一任务只提供认证health。

## 5. Windows / macOS生命周期（ADR-002）

- [ ] 默认由Desktop按需启动同用户Service子进程，退出策略清楚可见；浏览器独立使用时由桥接启动或连接，不能悄悄安装系统级守护。
- [ ] Windows：AOT用户进程/无控制台窗口，先应用内supervisor；可选“登录后启动”需用户开启，安装到用户目录。暂不采用LocalSystem Windows Service，避免跨用户文件和凭据权限混乱。Named Pipe可作为以后同用户认证桥接，用SID限定ACL；不要将per-user service当成无需注册的普通后台进程。
- [ ] macOS：先应用拥有的helper，macOS13+评估SMAppService LoginItem/LaunchAgent；旧系统保留手动/应用子进程模式，不擅自提高最低版本。签名、公证、Sandbox/App Group、security-scoped bookmark及Keychain access group须真机验证；默认不装root LaunchDaemon。
- [ ] 同一规范化数据根目录只能一个服务实例拥有写权；OS文件锁+握手身份防重复，端口只是地址不是身份。
- [ ] 崩溃重启指数退避上限、健康超时、待发送持久化恢复；挂起/锁屏停止录音和可选AI，启动空闲维护沿用5分钟+90秒策略。
- [ ] 更新用服务/数据库版本协商；切版本前停止写入、备份，更新失败保留旧二进制。只有未跨DB版本才允许直接回退程序。
- [ ] 首任务是手动运行的原型：stdin关闭或认证过期即退出；没有安装登录项、系统服务、托盘或自动重启能力。

参考依据：[Dart可执行文件与build hooks](https://dart.dev/tools/dart-compile)、[Windows服务账户](https://learn.microsoft.com/en-us/windows/win32/services/service-user-accounts)、[Named Pipe权限](https://learn.microsoft.com/en-us/windows/win32/ipc/named-pipe-security-and-access-rights)、[Apple SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice)。各平台helper/API可用性仍是后续验收项。

## 6. 受控接口与跨端协议（ADR-003，设计未全部实现）

- [ ] 新协议使用`/v1/`，与旧LAN`/api/`隔离；发布JSON Schema、Dart映射和TS生成类型。未知必需字段/不支持版本明确拒绝，不做静默降级写入。
- [ ] 桌面/Chrome不传SQL、表名或本机绝对路径。请求上下文包含clientId、workspaceId、scope、requestId、traceId；这些标识由认证会话绑定，不能信任正文自报。
- [ ] `GET /v1/health`仅报告协议/运行状态；后续`GET /v1/customers?cursor=...&limit=...`、`POST /v1/commands`、`POST /v1/ai/jobs`、`GET /v1/jobs/{id}`、`GET /v1/events?after=...`均按权限逐项开放。第一任务仅health，其他路由404。
- [ ] 普通查询返回有限投影和不透明游标，单页上限100；events用持久seq/恢复游标，通知只是失效提示，断线必须重新拉取，不能依赖单次通知永不丢失。
- [ ] 写命令必须携带操作名、UUID idempotencyKey、expectedVersion、经验证的字段patch；重要操作先`prepare`产生本机确认视图，再`commit`。
- [ ] 确认票据绑定会话、对象/字段摘要、版本、用途、有效期与一次性nonce；AI和网页内容不能伪造“已确认”。提交时复验版本，变更则重新确认。
- [ ] 同事务保存业务、操作日志、幂等结果与outbox；同key同摘要返回原结果，不同摘要409；版本冲突409返回可读差异，复用现有合并规则而非按设备时间整库覆盖。

示意命令（不是已实现API）：

```json
{"apiVersion":1,"requestId":"uuid","idempotencyKey":"uuid","command":"customer.update","entityId":"uuid","expectedVersion":12,"patch":{"companyName":"Example"},"confirmationId":"opaque-one-time-token"}
```

响应统一`{apiVersion,requestId,data}`或`{apiVersion,requestId,error:{code,retryable}}`，不回显Key/输入正文/堆栈。时间戳UTC RFC3339，任务/记账的本地日期独立`YYYY-MM-DD`和IANA时区；协议中钱/64位序列用十进制字符串，币种ISO4217，禁止JS精度丢失。文件引用fileId+内容hash+MIME/尺寸，不用盘符；AI结果保留来源版本/模型/模板版本。扩展只缓存短期页面投影，退出/撤销清理。

## 7. 多端与迁移

- [ ] Desktop按领域从直连仓储切换到应用服务再到远程adapter；每次保留同契约测试与关闭开关，禁止以“统一接口”为由重做全部UI。
- [ ] 手机保留本机数据库与同领域逻辑，不要求远程桌面在线；手机本地写入也经过应用命令接口。
- [ ] Chrome使用MV3新标签+受限内容脚本，Native Messaging host清单允许固定扩展ID；桥接只给短期能力，不把长期Key/主库放进扩展。遵守[Chrome官方Native Messaging规范](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)。
- [ ] Drive不能做活跃库同步；采用快照+不可变每设备增量包/内容寻址文件，详见[DATABASE.md](DATABASE.md)。
- [ ] 历史LAN保持协议兼容到迁移测试完成；同一业务只有一个写入者，不可让旧LAN服务与新Service各自独立修改同一事务状态。
- [ ] 业务读写接口、原始资料、AI结果、确认日志都有版本；AI不可用时仍可恢复/导出原业务，用户可选择是否导出AI派生数据。

## 8. 首任务验收边界

- [x] 纯Dart小包可独立运行/编译，默认127.0.0.1随机端口，短期256位会话令牌，不落盘、不打印。
- [x] 健康接口必认证；Host/Origin校验、过期/关闭/端口冲突/无效输入、未知业务与SQL路由拒绝均有测试。
- [x] 不导入Flutter/Drift、不打开fly.db、不发官方或AI请求、不修改现有App启动路径；Windows AOT在临时目录通过认证/拒绝/退出验证。
- [x] S0验证完成，保存独立本地回滚检查点。仅此health原型交付，Service数据库、Chrome、AI和生产安装仍未实现。
