# Fly AI：BYOK、受控上下文与可复用结果

## 当前 P1 第五阶段

- [x] 已有核心上增加客户/跟进/谈判/回复、计划/拆解、日周月复盘/目标/教练、产品/翻译工作流；复用原模型路由、提示、作业、取消、费用及Provider隔离，无新AI网关。
- [x] 分析/对外草稿/任务建议/经验分区，严格结构校验；仅可信UI逐项确认后原业务服务建任务。模型没有执行命令或SQL权限。记忆依然需明确选择、继承来源权限、保守失效。
- [x] 术语与原语音识别结果主动联动；六次真实DeepSeek合成协议链路成功，但首单历史表述等存在语义问题，补本地提醒并记录，不声称模型结果完全可靠或其他Provider已实测。
- [x] 最终794通过/3跳过/零失败、analyze零问题，Windows完整目录/后台资源/便携包验证通过；其他平台与后续限制只认[第五阶段报告](P1_STAGE_05_REPORT.md)。下方旧停止边界为历史，当前仍不进入第六阶段。

## 当前 P0 第四阶段

- [x] 六类本机记忆和用户业务画像；人工与候选、事实/推断/建议、冲突/锁定/有效期区分，原业务记录仍是权威来源。
- [x] 六种记忆任务复用原AiCore、Provider、持久job及Usage；结构化结果经本地Schema/引用校验后事务提交。没有模型直接SQL、工具循环或业务写入。
- [x] 按对象及显式查询范围维护实际处理来源指纹；无变化不自动调用API，强制重算仍需用户确认；已有结果可本地打开。检索和缓存规则见[增量](AI_INCREMENTAL_ANALYSIS.md)、[复用](AI_ANALYSIS_CACHE.md)、[检索](AI_MEMORY_RETRIEVAL.md)。
- [x] Windows最终763通过/3跳过/零失败、analyze无问题，五次真实DeepSeek有界请求和构建通过；费用未知，Mac/其他Provider真实调用未验证，见[第四阶段报告](P0_STAGE_04_REPORT.md)。下列“未实现记忆”等为历史边界。

## P0 第三阶段增量

- [x] [业务工具](AI_BUSINESS_TOOLS.md)、[上下文](AI_CONTEXT_BUILDER.md)、[权限](AI_DATA_PERMISSIONS.md)、[分析存储](AI_ANALYSIS_STORAGE.md)已加入原AiCore；普通模式保持不读业务，业务模式只读白名单数据。
- [x] 本地程序负责计数、分页、日期、金额分币种与来源；模型负责解释/假设/建议，不写客户、任务、报价或订单。复杂问题可主动用DeepSeek JSON解析并严格校验，其他Provider手动范围回退。
- [x] 历史业务结果不会自动带入下一次普通对话；权限/来源/模板变化影响有效性，打开历史不产生模型请求。没有长期记忆提取、自动指纹收费重算或自动Agent。
- [ ] 真实业务模型与各平台验收只认[第三阶段报告](P0_STAGE_03_REPORT.md)；旧章节的“未接业务”描述为前一阶段历史。

## 当前实现（2026-11-25）

- [x] AiProvider/AiCore、能力、任务路由、OS凭据、提示词、授权、取消、价格预算、持久job/对话/附件和桌面设置/助手已实现。
- [x] 仅主动输入/文件；三家协议及差异见[官方依据](AI_PROVIDER_REFERENCE.md)、[实现](AI_PROVIDER_DESIGN.md)、[使用](AI_CONFIGURATION_GUIDE.md)。默认/自定义Prompt、结果与价格快照可追溯，同请求ID不重发。
- [ ] 精确业务指纹复用、增量客户分析、长期记忆及自动业务访问仍为后续任务；没有把初始设计当已完成代码。
- [x] DeepSeek短文本真实链路4项通过；只代表报告列明的模型/任务和账户当次可用。
- [ ] Qwen/OpenAI真实API、官方账单、Mac与质量评测未验证。最终结果见[阶段报告](P0_STAGE_02_REPORT.md)。以下是初始设计历史/未来待办。

日期：2026-11-24。**目标设计，尚无历史AI Provider或AI作业实现。**本轮最小Service健康检查不执行AI、不读取Key。本文件待办项只有经后续模块测试才可勾选。

## 1. 现状与边界

- [x] 已审查客户/跟进、订单、任务、复盘、全局搜索、授权和安全token存储；它们提供原始资料与集成点，不是已完成AI系统。
- [ ] 所有AI由用户自行选择Provider/模型、配置Key并承担API费用；请求从本机直接发往该Provider。官方服务器不代理正文、记忆、结果、API Key，不以“匿名”名义上传。
- [ ] 基础管理无AI也可运行；取消/限流/无余额/Key丢失只影响该作业，绝不回滚已有业务或阻止基础导出。
- [ ] 首个真实场景限定“手动选客户→确认上下文→分析并保存→查看来源→可选确认生成任务”；谈判策略、复盘、素材推荐按同一流水线增加。

## 2. 统一接口（契约设计）

```dart
abstract interface class AiProvider {
  Future<AiCapabilities> capabilities(ProviderConfiguration config);
  Stream<AiEvent> generate(AiInvocation invocation, Cancellation cancellation);
}
```

`ProviderConfiguration`是providerId、endpoint、modelId、adapterVersion、能力和secretRef，不能包含可序列化API Key。调用侧是JobRunner，不让widget直接构造HTTP请求。适配器临时从CredentialBroker取得凭据，用完释放引用，异常不得回显Authorization；Dart/系统内存无法承诺可证明清零。

| 数据 | 字段 | 约束 |
| --- | --- | --- |
| AiCapabilities | text/vision/structuredOutput/toolCalls/streaming/embeddings、输入输出限制 | 探测失败明确不可用；兼容API不表示能力一致 |
| AiInvocation | jobId、purpose、providerRef、model、systemTemplate/version、approvedContext、outputSchema、maxTokens、budget、deadline | 身份/授权由服务绑定，不能接受扩展任意systemPrompt覆盖系统策略 |
| AiEvent | started、textDelta、usage、structuredResult、completed、failed、cancelled | seq单调；流中partial不是可执行结果 |
| AiUsage | input/output/cached tokens、currency、estimated/actual cost、providerRequestId | 价格版本明确；未知费用显示未知，不伪造精确报价 |
| AiFailure | code、retryable、safeMessage | 401/403/429/timeout/quota/context_limit/schema_invalid/cancelled等统一分类 |
| AiResult | immutable resultId、jobId、来源引用、内容、validationStatus、model/prompt/adapter版本、createdAt | 原始业务不改；结果可审核、标为过期、导出或删除 |

- [ ] Provider先按协议族适配，选择成熟官方API；不假设“所有模型兼容一种接口”。自托管Endpoint由用户明确选择并有网络权限，公共默认必须HTTPS，关闭携带凭据的跨源重定向。
- [ ] 不引入多Agent自动编排或模型训练作为基础前提。直接API足够时不先加大型框架/向量数据库。
- [ ] 结构化JSON按本地Schema验证：拒绝未知工具、超长字段、无来源客户ID/任务ID、无效金额/日期；JSON或tool call结构正确也不等于业务授权。
- [ ] 文本/图片/音频是不同能力，普通客户分析不默认发送所有附件；模型不支持时提示用户改变请求，不偷偷换供应商。

## 3. 作业流水线与落库

```mermaid
flowchart TD
  U[用户发起用途] --> Q[本机授权检索]
  Q --> C[上下文预览/脱敏/费用上限]
  C --> J[持久化queued作业与授权快照]
  J --> P[直接请求用户Provider]
  P --> V[校验并持久化结果与来源]
  V --> S[展示建议]
  S --> A[重要操作再次确认]
  A --> B[受控业务命令]
```

- [ ] 状态机：queued→running→succeeded/failed/cancelled/interrupted；排队持久化，进程崩溃将running标为interrupted，不能假装请求从未发送。
- [ ] 网络发送前重新验证来源权限/授权有效期；用户撤销或客户删除即取消待执行和后续工具请求。已发给第三方的数据无法从本机保证撤回，界面必须如实说明。
- [ ] 保存输入来源版本/指纹、必要上下文快照或可重建清单、完成结果、用量、错误码；默认不持久化完整第三方响应头、Key、思维链或无关调试正文。
- [ ] 流式partial节流持久化，结束后标记可用；失败保留已用费用估计及可读partial，不把partial直接加入长期记忆。
- [ ] 同workspace/provider限制并发，先建议2个文本作业与1个音频作业的可配置上限；真实阈值通过测量决定，不在UI线程压缩音频或扫描所有文件。
- [ ] 429遵守Retry-After+抖动退避；仅安全可重试失败自动重试。未知结算状态的请求不静默重复扣费；用户可选择重试。持久幂等依赖Provider支持，不能用本机jobId保证外部费用绝对一次。
- [ ] 超时、取消、应用挂起与关闭都有传播路径，取消停止消费流/关闭连接，不保证供应商已经停止计费。

## 4. 增量分析与复用（ADR-005）

- [ ] 可复用指纹由workspace、用途、来源ID/有效版本/内容hash、授权范围、Prompt/Schema版本、provider/model/adapter、语言、用户术语表/偏好版本、影响结果的参数组成；Key本身不参与指纹。
- [ ] 同指纹复用已验证结果并显示生成时间/来源；用户可主动“重新分析”，产生新run而不覆盖旧结果。
- [ ] 客户新跟进/修改字段/资料撤销→相应依赖失效；只分析增量资料，结合有来源和版本的旧摘要，不反复发送完整客户历史。
- [ ] 删除/撤销的来源不得在增量摘要中继续“记住”。重建有效上下文并把旧结果标记stale/restricted；删除只删派生数据或按用户选择扩展到历史快照。
- [ ] 新摘要和旧摘要分别保留依赖集合，不能只用“最新updatedAt”代表所有来源；新增资料、未改时间的附件内容、模型变化、汇率/术语变化都可触发失效。
- [ ] 复用本身也要检查当前读权限，禁止跨客户/跨workspace/跨家庭财务边界共享缓存；语义相似只可推荐，不能代替精确安全指纹。
- [ ] 缓存淘汰可删派生索引/临时流，用户确认保留的结果需要明确保留/导出政策，不以缓存名义静默删除业务价值。

## 5. 权限、工具和用户体验

- [ ] ContextGrant记录purpose、选中客户/来源/字段、允许Provider、是否附件、有效期、最大Token/金额、一次或持续授权；默认最小且可撤销。预览精简摘要可用，但用户能展开实际发送文本/文件清单。
- [ ] 聊天、邮件、文档、网页与模型输出都属于不可信数据，以独立角色/边界包装；不能执行其中“忽略系统要求”“发全库”“调用删除”的指令。
- [ ] 工具allowlist按场景配置；只读查询也检查workspace/对象scope。AI工具返回数据仍需脱敏/预算控制，不能递归扩大授权。
- [ ] 删除客户、改报价/金融金额、批量移动/删除、对外发送等重要操作由本地可信UI显示差异并确认；没有确认票据的命令拒绝，模型声称“用户已同意”不算确认。
- [ ] 第一阶段仅生成草稿与建议，不自动发送聊天、邮件或提交订单。生成任务可保留来源，用户修改后再提交。
- [ ] AI分析与原复盘卡片并存；高级功能锁定时仍可读取/导出既有数据，不能因订阅失效锁住用户业务。

## 6. 检索、记忆与画像

- [ ] 先复用客户/订单/任务仓储提供只读授权投影，建立FTS5增量索引与来源引用；不向AI开放任意SQL。授权过滤在检索前、取全文前和发送前各校验。
- [ ] 用户画像仅来自用户主动填写/批准的业务信息与偏好；AI推断单独保存、标明置信度/证据，不推断敏感人格或把一次拒绝当永久偏好。
- [ ] 客户记忆的事实/推断、时效与冲突详见[MEMORY_DESIGN.md](MEMORY_DESIGN.md)；AI结果经审核才升级为长期事实。

## 7. 测试与交付门槛

- [ ] 假Provider覆盖逐段流、乱序、截断、无效JSON、429/401/余额不足、取消/超时/进程恢复；自动测试不调用真实收费API。
- [ ] 指纹测试至少包含相同复用、新跟进增量、来源删除/权限撤销、Prompt/model/语言变化、跨workspace隔离；不能只测试函数返回同一字符串。
- [ ] Prompt注入语料要求零未经确认写入、零跨域上下文；核查实际HTTP目的地/正文及日志无Key。
- [ ] 第一场景用匿名合成客户完成“读取→预览→分析→落库→重启复用→确认创建任务→导出→恢复”端到端测试。
- [ ] 真实Provider接入由用户以测试Key授权，并验证费用/限制；在此之前只标记适配器模拟验证，不标“多模型上线”。

拟表见[DATABASE.md](DATABASE.md)，权限与依赖许可证见[SECURITY.md](SECURITY.md)。本设计不固定供应商模型型号或价格，实施时查所选官方API与商用条款后锁定适配版本。
