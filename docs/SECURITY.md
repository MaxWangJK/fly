## Copilot0.7安全边界（2026-12-07）

- [x] 不以显示名、LID或线程ID冒充手机号/个人ID；模糊号码匹配关闭、重复匹配不自动挑选。
- [x] DOM仅ISOLATED公开内容，资料抽屉由用户操作触发；同名旧抽屉无新的证据不复用。无内部Store/cookie/历史自动滚动/自动发送。
- [x] 未入CRM记录不生成虚假客户；会话/来源/Job/比较严格按workspace/user/principal/绑定隔离，删除客户/消息及撤权仍阻断旧结果。
- [x] 历史分析仅放宽旧客户资料/背景/提示词时间版本，不放宽Provider授权、模型目标、Memory版本、原文修订和删除校验；不会成为有效缓存。
- [x] DeepSeek `user_id`只发用户/workspace匿名SHA256值，按官方JSON Body协议，不放手机号/邮箱。测试Key仅通过关闭回显stdin进OS Vault，5次有界合成验证后清理，包/源码/Git均不含Key。
- [ ] 本人平台账户的可靠公开识别尚未实机验证；本机浏览器作用域不是平台账号认证。真实网站兼容性仍需用户测试。

# Fly 数据安全、权限与第三方许可

## Chrome 6E 可信客户端

显式Desktop启用、当前workspace OS Vault策略/Host摘要固定、受信Chrome父进程核验、固定allowed_origins、逐请求签名安装元数据及scope复验共同使用；关闭/撤销不静默恢复。V1/V2冻结，V3迁移需明确确认。预设不含SQL/Key/任意路径/Shell/家庭财务，不等于AI费用许可。父进程证明不是硬件证明，无法防御已能读Vault/篡改安装的同一OS账号恶意程序。隔离真实Chrome/Native/Service自动连接与任务写入已验，用户原Profile及真实平台未验。详见chrome/TRUSTED_CLIENT.md和P1_STAGE_06E_REPORT.md。

文件库按用户要求改为Desktop固定唤起；Desktop经其专属认证接口登记当前安装摘要到OS Vault，浏览器不能指定可执行文件或参数。Service逐次复验当前scope和安装，网页按钮只观察结构、不读取正文；浏览器不预载业务文件。父进程检查显式加载系统PowerShell模块，只修复子进程环境、不放宽签名和父进程限制。


## Chrome 6D 增量安全边界

- [x] 网站/业务/Provider三层许可独立；四optional origins，精确HTTPS与Business路径运行边界，可信手势请求/真实contains，不扩大all_urls。内容脚本无业务token，MAIN world/内部Store/自动历史滚动/自动发送/反检测关闭。
- [x] 严格平台身份与principal隔离、同客户来源逐条重验；网页标题不是账号认证。诊断默认脱敏；聊天不可信正文不作为系统指令。
- [x] 截图仅主动可见页→本机预览裁剪确认→独立scope→原文件导入；有界内存/分块/哈希/目标重验/路径边界/事务/幂等；不发送AI。cross_file0.3.5+5原依赖改直接锁定，BSD-3-Clause及原许可清单随工件。
- [ ] Chrome原生弹窗/真实账号及macOS未验，平台和商店要求另行核对，浏览器授权不是平台自动数据收集许可。无“不会被检测/封禁”承诺。官方依据见chrome/*_COMPATIBILITY及SITE_PERMISSIONS。


## Chrome 6C（2026-11-30）

- [x] 原Native固定ID/Host、Protocol1、OS vault、单executor及loopback签名加密保持；新文件/Quick/术语/话术/人工业务操作/媒体权限分别默认关闭。没有API Key、desktop token、SQL或本机路径进入Chrome普通存储/网页。
- [x] 文件目录边界、真实路径与Windows junction拒绝；分块/快照/队列/缓存/磁盘/过期有界，完整hash和撤权/索引/绑定逐次复验。nonce记录8192完整时间窗，重放409和容量429分开，未以提前清理重放记录换取吞吐。
- [x] 快捷文字只发主动输入和明确选择的术语；可选客户背景严格继承原业务/Provider授权及来源。文件/翻译/话术不推进聊天分析检查点或自动写Memory；媒体独立主动附件与能力/费用确认，无麦克风或历史媒体下载。
- [x] 人工业务写入只从可信扩展页固定操作、短期预览/确认、绑定/版本/撤权、同事务/幂等，保留原Desktop Action Center边界；模型/Content Script没有这些写权限。网页收集只读主动选择与必要页面信息，避开表单，去URL查询凭据，不扫描联系人或all_urls。
- [x] 新代码无新增依赖；许可证复用已锁定Dart/Flutter/SQLite/crypto/cryptography及原分发LICENSE/NOTICE。流式SHA为本项目实现，经平台hash向量对照，不复制不明许可库。Normal备份不含OS凭据/临时缓存。
- [ ] 真实第三方平台注入/附件、模型语义/账单、macOS和系统DPI未验；不能把Mock或合成UI截图视为安全审计。第三方已收到的数据、旧备份和磁盘取证擦除不能由此保证。

## Chrome 6B（2026-11-30）

- [x] 原Native Protocol1固定来源、OS vault、loopback签名/加密保持；chat敏感权限不由旧绑定权限继承，Provider/地址仍需单独业务授权。扩展不持久化聊天数据库或AI Key。
- [x] 聊天是不可信证据，只有可信Service内扩展点能提供业务上下文。严格Schema/引用校验，无模型SQL/任意文件/业务写工具；商务回复仅草稿和复制，不自动发送。
- [x] 排队/出站/提交重验绑定、来源及授权；取消/失败不推进分析水位，未知费用不自动重发。来源删除中断作业且防止晚到模型结果复活正文；用量账本保留。
- [x] 分析准入串行防止多标签竞态重复计费，原service_commands保存最小幂等回执，Provider执行仍复用唯一AiCore。真实测试凭据的明文工具输入被自动审批拒绝后未绕过；本轮真实Provider调用为0。
- [x] 无新增运行依赖；Chrome原生HTML/CSS/JS及已锁定Dart/SQLite/crypto/cryptography复用。Native帧/请求/响应和查询规模有界。
- [ ] 普通网页/账号真实兼容、安全审计、macOS和第三方已处理数据撤回不由本机自动测试证明。截图用合成资料，真实聊天不进入Git。备份可能仍含历史，删除不承诺取证擦除。

## 当前 P1 第五阶段安全边界

- [x] 同一loopback/desktop认证范围提供工作流与有限行动，不给模型、business身份或网页写入接口。模型只输出白名单草稿，对象由本机绑定，即使关闭记忆也不能把客户A工作流查询绑到B。
- [x] 默认关闭任务写许可；编辑→2分钟服务端草稿预览→可信UI明确确认→原命令/版本/来源/客户/权限/有效期复查→同事务执行和幂等回执。没有AI自报同意、自动改报价/订单、任意SQL/路径或发送消息。
- [x] 同范围活动请求及提交时已完成有效结果再次检查，避免多窗口重复收费；网络不确定保留请求ID供查询。明确本地预检拒绝则草稿可继续编辑。取消仍可能计费，费用未知保持null。
- [x] 客户增量只允许来源未变的追加记录及节省字节的显式历史摘要；保留全部来源指纹，不用旧摘要覆盖原始资料，旧Job/记忆失效影响依赖结果。术语/经验仍按原权限和敏感词哨兵处理，不将私人财务纳入工具。
- [x] 无新依赖/许可证或官方业务上传；六次真实测试仅合成库，OS密钥与目录清理。语义、语言与商务承诺提醒可漏报，不能代替人工核对或安全审计。详见[第五阶段报告](P1_STAGE_05_REPORT.md)。

## 当前 P0 第四阶段

- [x] 记忆API沿用desktop身份/loopback/Host/Origin保护，业务token、网页、模型无管理权限；人工修改需版本/幂等，破坏性删除及冲突替代需可信UI确认。
- [x] 出站必须同时具有memory权限和所有原资料/旧记忆继承权限；按Provider及HTTPS地址隔离。原来源变化、依赖记忆修改/删除或撤权后拒绝复用。客户A不自动获得客户B记忆，普通表达偏好排除个人客户及价格/订单来源。
- [x] 模型输出仅候选JSON，来源S1等必须能映射到此次实际发送记录；不能设置确认/锁定/权限/对象ID。恶意指令仅是不可信数据，应用层没有提供SQL或业务写工具。
- [x] 永久删除移除记忆正文/来源/修订，并清理既有作业中的派生记忆上下文副本；独立AI结果、历史消息及离线备份需分别管理，不承诺物理擦除或撤回第三方数据。
- [x] 没有新增依赖、官方网关或业务上传；API Key仍在OS vault，普通备份无密钥。完整规则见[记忆权限](AI_MEMORY_PERMISSIONS.md)。
- [ ] 系统级对手、语义泄漏零风险、macOS原生和其他Provider真实接口未获验证，不以提示词/Mock宣称安全审计已完成。

## P0 第三阶段增量边界

- [x] 用户明确授权真实客户联调，仅在一致性隔离快照中选择一位客户及最近跟进，原库前后校验不变；公共证据无真实资料/分析正文，临时OS凭据和快照已清理。此授权不扩展为静默全库或任意接收方出站。
- [x] 用户明确授权新配置默认关窗常驻及用户登录启动，首次运行告知、设置可关闭/停止；仍只监听回环，不提升权限，不扩大LAN/AI权限。macOS及真实注销登录未验证。

- [x] 新业务API只接受desktop身份、loopback及原Host/Origin认证；业务token、网页和模型输出不能修改权限，不能进入desktop SQL通道。
- [x] 所有业务权限默认关闭，按Provider和HTTPS地址绑定；客户基本资料不隐含联系方式/备注/跟进/产品价格/销售额授权。家庭财务、银行、成本、凭据和任意设置排除。
- [x] 参数白名单、枚举/日期/长度/分页验证、最大4调用、有限超时/上下文/预览缓存；查询与上游发送前双重权限及指纹检查。不接受模型自报已授权，不将业务正文当系统指令。
- [x] 旧业务分析消息不隐式出站；来源变更/删除、权限或模板变更影响有效性。主动附件仍逐次确认；产品文件工具只有索引，无路径或正文。
- [ ] 安全自动化、真实接收方与平台范围分别记录在[第三阶段报告](P0_STAGE_03_REPORT.md)；不宣称提示词能证明永不幻觉或抵御同OS用户恶意程序。新增代码没有引入第三方依赖。

## 当前 AI 安全边界（2026-11-25）

- [x] 用户主动调用才通过HTTPS直达已确认服务商，无Fly网关；拒绝官网作为AI Base URL。密钥按地址隔离，不自动切供应商、不关闭TLS、不携密钥跟随重定向。
- [x] OS vault读接口仅返回hasKey；配置、日志、数据库及普通备份无Key，合成密钥哨兵检查通过。不承诺防御同OS用户恶意软件。
- [x] AI API只给desktop身份、拒绝Origin/跨站；无SQL、工具、业务修改及任意路径接口。仅发送主动输入、文件及同意的历史。Markdown不加载远程图片/脚本。
- [x] 请求/附件、SSE事件及总字节、响应、超时与并发有界；错误固定代码，不回显上游正文。合成音频临时存储需授权，仅从指定HTTPS存储域下载，不向其携带API Key。
- [x] 活动AI拒绝备份维护，停服先取消；完整备份包含本地AI数据和附件，不含密钥。删除本机历史不能撤回上游处理或自动清理历史备份。
- [x] 本轮无新增依赖，复用锁定Dart/Drift/SQLite/ffi/crypto/markdown等既有许可；用户仍需遵守各API服务条款、地区和计费条件。
- [x] DeepSeek真实测试仅发送合成文本，系统临时凭据、服务和测试目录清理通过；无密钥回读、测试文件中未发现密钥。
- [ ] 其他Provider/账单、Mac、完整SBOM及安全审计未完成。本节不是安全认证。下方“无出站”仅是第一阶段历史状态，AI新增出站受本节约束。

## P0 本机服务实施更新

- [x] 新服务仅127.0.0.1随机端口，OS凭据中独立business/desktop随机密钥，发现文件不含token。无硬编码认证密钥、URL token、公共SQL或任意文件路径API。
- [x] 拒绝未认证、Origin（含null）、Fetch浏览器标头和错误Host；JSON请求1MiB/24并发限制、字段/引用/版本校验、幂等事务、固定错误码，无请求正文/凭据日志。服务无主动出站请求。
- [x] 高权限Drift兼容通道仅允许desktop身份及固定协议版本；business身份不能使用。它是旧原生UI迁移边界，禁止未来插件/AI复用。
- [x] Windows Credential Manager真实合成密钥写读改删通过；macOS使用Keychain原生API但未实测。OS凭据不进入普通业务备份。不能宣称能抵御同用户恶意软件、调试器或已被攻陷的桌面进程。
- [x] 原有匿名统计默认停用；新装LAN默认不监听。已有授权/版本更新保持必要业务边界，不因本轮恢复官方业务云入口。
- [x] 恢复先验证归档路径/链接/大小与摘要、schema和DB完整性，确认后预备份；回滚失败时保存唯一原始副本。API没有删除客户/任务端点，旧UI删除仍需既有确认。
- [ ] 真机Mac签名/Sandbox/Keychain/登录项、断电/磁盘拒绝/大规模DoS与完整依赖SBOM还需验收。本节不是安全认证。

直接依赖sqlite3 3.5.2（Dart封装MIT、SQLite原生公共领域）、ffi 2.2.0和stream_channel 2.1.4（BSD-3-Clause）均为原锁定传递依赖转直接使用，没有升级。Drift remote是固定2.34.3的实验性原生接口，仅用于兼容通道，升级前必须重跑互操作测试。发布还需随包携带相关LICENSE/NOTICE。

日期：2026-11-24。本文同时记录现状差距与目标要求，不是“已通过安全认证”。当前审查不读取真实业务库、真实API Key或私有签发密钥，不部署或清理生产数据。

## 1. 数据分区与官方边界

| 分区 | 允许目的地 | 默认策略 |
| --- | --- | --- |
| 客户/沟通/订单/任务/复盘/业务文件 | 用户本机；用户授权的设备/自有存储；此次AI用途所需最小片段到选定Provider | 官方禁止接收；不以日志/备份/崩溃报告绕过 |
| AI结果/记忆/业务画像 | 本机与用户主动选择的加密备份 | 官方禁止接收；跨客户/跨workspace缓存隔离 |
| API Key/OAuth refresh token | OS凭据存储；调用时仅送往绑定接收方 | 主库/普通备份/Chrome/localStorage/日志中禁止明文保存 |
| 官方授权/订单/支付/版本查询 | 官网必要服务 | 最小账户/付款/版本元数据；不得附业务正文 |
| 家庭财务 | 当前电脑及其既有备份 | 默认不对AI、扩展、LAN或Drive开放；扩展范围须用户明确新要求 |
| 匿名安装/日活 | 当前旧代码会发随机安装ID+1/2，无正文 | 新官方白名单中未当然允许，列P0停用/重新授权，不伪称已删除 |

- [ ] 官方部署只启用必要路由；旧`server/app/main.py`业务同步/文件/账户组件不直接复用为新版官方后台。先盘点是否存在历史生产资料、提供导出与保留说明，再另行授权处理，不直接删库。
- [ ] 出站Policy按目的地类别和数据类别校验；只能经统一网关发送，不靠“UI隐藏了按钮”阻止业务泄露。默认禁止官方业务sync端点，拒绝重定向携带凭据。

## 2. 当前防护与差距

- [x] 现有云/LAN客户端token使用flutter_secure_storage；账号/目录作用域key有hash命名，部分传输拒绝跨源重定向。已有安全存储不等于AI Key模块已完成。
- [x] LAN配对码短时/轮换、尝试限制、设备token哈希/撤销，WebSocket通知和分块限制；旧LAN仍监听anyIPv4并使用HTTP，是已知迁移风险，不可当作安全浏览器API。
- [x] 文件库路径/名称检查、书籍HTML清洗+CSP、备份对象SHA256、恢复integrity_check已有；旧附件路径防护和外部入口仍需统一。
- [x] 本地授权验证Ed25519签名与机器码；测试构建授权门禁关闭，网站销售/支付尚未启用，不能视为已完成商业鉴权。
- [ ] 普通业务库/备份并未通用加密；数据根目录可能在共享磁盘。增加用户可理解的磁盘/备份保护，不能把加密书包保护宣传成全库加密。
- [ ] 当前`main.dart`备份失败debugPrint可包含原异常；需统一白名单错误码/脱敏，删除路径、邮箱、客户名、请求正文和Key，旧崩溃输出需专项检查。
- [ ] Android全盘存储权限、共享fly目录和macOS Sandbox路径权限须商店专项审查；未来系统扩展不可继承“能打开App就能读全部数据”的假设。

## 3. 本地Service威胁模型

保护对象：主数据库/附件/Key、用户会话、确认操作、完整性与可恢复性。攻击面包括恶意网页、Chrome内容脚本、伪造本地进程、LAN来访者、导入归档/文件、模型提示注入、恶意依赖及被盗设备。

同一OS账户被完全攻陷不能靠loopback bearer彻底隔离；仍需最小权限、OS进程/文件ACL和明确安全边界，不能承诺防所有本机恶意程序。

- [ ] Service默认只绑定127.0.0.1/受控本机IPC，不接受0.0.0.0或“自动发现全网”；LAN必须用户主动开启，TLS/证书指纹配对、设备撤销与权限独立于本机客户端。
- [ ] loopback不等于认证：随机短期会话、workspace/client绑定、scope、TTL、撤销与重启轮换。端口发现不泄露密钥；配置文件只有地址/版本，不存长期bearer。
- [ ] Host严格限定真实监听地址与端口，拒绝DNS rebinding；默认拒绝全部浏览器Origin（含null），不使用Access-Control-Allow-Origin:*。若后续启Chrome访问，仅允许已配对固定扩展ID和受限scope，CORS本身不是认证。
- [ ] Chrome优先Native Messaging，由host清单allowed_origins限制扩展，OS安装位置受保护；内容脚本不直连主库，不信任网页注入的userId/customerId/权限声明。
- [ ] 请求有大小/并发/超时/每会话限额，响应禁缓存、错误不回显请求。WebSocket同样校验认证/Origin/Host，浏览器不能把token放URL或持久存储。
- [ ] 第一个原型只接收内存短期token、health scope，不读写DB或文件，无LAN与浏览器授权；stdin EOF/到期即退出。它不替代生产凭据Broker/安装器/Native Messaging注册。

## 4. 凭据安全与恢复

- [ ] 定义CredentialBroker：`store/read/delete/rotate(secretRef, purpose, clientGrant)`，Provider配置仅持有opaque引用。只有JobRunner/对应adapter得到短暂可用Key；前端显示掩码，读取原Key要明确用户动作。
- [ ] Windows凭据按当前用户保护（现有插件/DPAPI或Credential Manager适配）；macOS/iOS用Keychain与受限access group；Android用Keystore支持的安全存储。独立Dart不能直接依赖Flutter插件，先做受限原生/宿主桥接，逐平台真测。
- [ ] Key和token不放dart-define、命令行、环境变量、普通settings、Git或崩溃附件。首原型的stdin临时会话不是AI Key，也不持久化。
- [ ] 密钥更换/Provider endpoint变化撤销旧作业授权，禁止把同Key自动送给不同域名；用户自建本地AI endpoint需明确allowlist和“仅本机/自有网络”网络策略。
- [ ] 备份默认不含OS绑定Key。跨机恢复提示重新输入/授权；可选密钥导出必须用户单独确认、强口令KDF+AEAD、格式版本与恢复测试，不作默认后台功能。
- [ ] 设备被盗可撤销应用/Drive OAuth/设备授权；本机删除Key不代表第三方立即撤销，提供指引但不能伪称已完成外部撤销。

## 5. 重要操作、AI与文件

- [ ] 所有新业务写接口检查认证、对象权限、字段校验、expectedVersion、幂等与事务。所有UI最终迁移到同一应用接口，但本轮不让AI拥有任意SQL/脚本/路径执行能力。
- [ ] 删除客户/文件、改报价/金额、批量更改和对外发送必须可信本机UI确认；确认票据绑定完整操作摘要/版本/actor、短时一次性，不能正文传`confirmed:true`代替。
- [ ] 客户消息/网页/附件/模型输出为不可信数据，角色隔离+内容边界+工具allowlist；禁止将其当系统指令或拼成shell/SQL。结构化输出验证仍需授权检查。
- [ ] Provider发送前预览最小上下文/接收方/费用，持续授权可撤销；不默读其他App聊天、自动客户识别、后台全部输入或无障碍服务。
- [ ] 文件访问按fileId解析根目录内受控真实路径，验证符号链接/Windows junction、不跟随未授权链接、避免检查后替换；未知可执行文件不自动运行。
- [ ] 归档检查规范化路径、绝对路径/..、链接、文件数量/总量/压缩比、MIME与真实内容；临时目录权限和清理、病毒扫描集成按平台评估。
- [ ] 日志仅事件码、请求ID、耗时、计数、状态；禁止客户片段、完整路径、邮箱、Key/Authorization、音频、原请求。测试通过植入哨兵敏感值扫描stdout/stderr/日志/错误响应。

## 6. 依赖/开源许可审查计划

下表是截至2026-11-24的源码/上游LICENSE初筛，**不是全部传递依赖或商用发布许可已经通过**；模型/API服务条款独立于客户端库许可证。

| 项目/用途 | 初筛来源与许可 | 决定与待办 |
| --- | --- | --- |
| Drift / 本机数据库 | [MIT](https://github.com/simolus3/drift/blob/develop/LICENSE) | 复用锁定版本，保留版权/许可；验证生成器和native assets |
| Dart shelf / 可选HTTP路由 | [BSD-3-Clause](https://github.com/dart-lang/shelf/blob/master/LICENSE) | 后续需要复杂路由才引入，首任务不加依赖 |
| SQLite / 主库及全文 | [官方public-domain说明](https://www.sqlite.org/copyright.html) | 复用；原生二进制/扩展及其来源另外记录 |
| LocalSend / 传输实现参考 | [Apache2.0](https://github.com/localsend/localsend/blob/main/LICENSE) | 保留Fly事务同步；按需借鉴传输，不把文件发送替代数据库合并，不整包二次开发 |
| whisper.cpp / 可选离线ASR | [MIT](https://github.com/ggml-org/whisper.cpp/blob/master/LICENSE) | 后期评估，权重/语料/转换文件单独审，当前不捆绑 |
| sherpa-onnx / 可选离线ASR/TTS | [Apache2.0](https://github.com/k2-fsa/sherpa-onnx/blob/master/LICENSE) | 逐voice/model单独审批，当前不安装或下载 |
| video_player/fvp/MDK/FFmpeg | 现有[媒体许可记录](../assets/licenses/windows-media.txt)，BSD组件、SDK特定条款、动态LGPL2.1+运行库 | 原锁版本保留；升级前复核SDK授权、源代码提供/可替换链接义务、NOTICE/打包内容；不能笼统标MIT或“全免费无限制” |
| FastAPI/Python旧后台 | 已有requirements范围与venv | 暂不重用为官方业务库；锁定发行依赖/SBOM与安全修复，不因已有测试就宣布许可完成 |
| Chrome/ASR/翻译/Drive API | 官方API/商店/数据与隐私条款 | 使用成熟API，OAuth scope/品牌/费率/地区/数据保存需实施时复核；库开源不等于API免费 |

- [ ] 生成已解析直接及传递依赖SBOM：name/version/source/commit/hash、license表达式、LICENSE/NOTICE位置、native下载URL/hash、模型许可证、使用/链接/分发方式、审查状态/责任人。
- [ ] 优先MIT/BSD/Apache2等可商业分发候选，但仍履行署名/NOTICE/专利条款；GPL/AGPL/非商用/来源不清组件先阻止进入发布，需逐项评估，不能自动将条款冲突当作无关。
- [ ] 固定tag/commit与工件hash，禁止将main分支LICENSE初筛当成已锁定版本最终审批。每次升级输出依赖差异和安全公告复核。
- [ ] 模型/语料/字体/图片/词典/声音素材分开登记；没有权重商用授权时不提供官方下载包，不声称训练数据权利已核实。
- [ ] 发布前检查客户端/安装器含第三方许可与必要源代码获取说明；官方/第三方源码免责声明不替代履行对应分发条件。

## 7. 安全测试门槛

- [ ] 本机接口：未认证/错误/过期/撤销token、恶意Origin/null、恶意Host、跨workspace、重复命令、权限越界、资源耗尽与退出释放。
- [ ] AI：Prompt注入语料、无关客户/家庭数据隔离、工具调用越权、确认票据篡改/跨操作复用、重定向/SSRF、Key及上下文日志哨兵。
- [ ] 存储：路径/链接/恶意ZIP、加密包篡改、磁盘不足/崩溃、备份/恢复一致性、删除墓碑、防旧结果重新出现。
- [ ] 原生：Keychain/Keystore/Windows凭据真实适配、文件ACL、安装/更新签名、撤销、卸载与残留；Windows不能代验macOS/iOS。
- [ ] 发布阻断条件：官方收到业务正文/Key、未经确认修改、跨客户泄露、数据库丢失、未知许可证/模型再分发权。必须先修复并留下证据，不能仅增加免责声明。

## 6D收尾来源/期限修补

- [x] 聊天派生Memory freshness复验当前渠道绑定，避免换绑后在另一渠道继续使用旧客户事实；统一绑定键与旧WhatsApp兼容，不改原记录。
- [x] 文件会话仅有效推进可续15分钟无活动期限，最多1小时，重复块与轮询不能保活；逐块身份/源/绑定复验及资源上限不变。

6E Workspace writes use a server-owned short-lived plan rather than accepting browser-supplied arbitrary Desktop command names. Plans copy their input, are principal/grant/version-bound and bounded in count/TTL. Commit has no editable fields and reuses the original transactional command receipt; scope and grant changes roll back pending transactions. Browser RPC response is a narrow projection, not the full internal receipt. Only trusted Workspace pages can request these routes; chat pages, content scripts, AI and Copilot do not inherit them. No customer deletion or money mutation is introduced here.
