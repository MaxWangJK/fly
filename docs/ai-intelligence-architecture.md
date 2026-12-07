# Copilot V2 当前实现与后续架构

本文件合并Prompt、Context Builder、Snapshot、Memory、缓存及用量设计，避免创建内容重复的说明。当前是第一模块，不代表原任务书全量完成。任务与状态见ai-intelligence-v2-development-plan.md。

## 当前调用链

Chrome `extensions/fly-copilot` → 原Worker/Native Host → 认证loopback → BrowserChatService → ChatAnalysis → AiCore → 用户Provider。复用唯一executor、原Job/Usage/Memory和聊天七表；Schema仍27，不新增数据库或后台模型调度器。

用户先确认平台账户及客户绑定，再主动采集或导入，预览发送范围并确认费用。一次启动最多一个Job，无自动增量→分析→回复串行调用。侧栏打开、历史查看、背景保存与缓存命中均不调用模型。

## Prompt管理

资源：`resources/ai/copilot/common_rules.md`、四个任务md及registry.json；Schema在schemas/。每个任务版本1.0.0，协议1.0，独立内容哈希。`tool/generate_copilot_prompts.py`将资源编译为copilot_prompts.g.dart，供Dart CLI AOT/Flutter共用，无运行时任意文件读取。修改资源必须更新哈希、重新生成、格式化并执行copilot_tasks_test。换行规范化为LF后计算哈希，Git历史用于版本回退；普通用户Prompt管理界面尚未实现。

CopilotTask提供任务政策及类型校验，ChatAnalysis补充所有原始消息ID/修订与引用检查。新增协议采用统一外壳，包含summary/findings、双语reply、memories候选、intelligence、coaching；每任务有独立Schema、指令和预算。此处是对素材中互相重复的两套JSON协议的统一，不同时维护互不兼容的两套返回格式。旧插件无task的请求继续按原协议处理。

## 上下文和预算

Quick最多12条近期消息/输出600，Smart40/1800，Deep60/4500，Incremental60/1000。所有任务继续受原模型/全局预算和24KB业务输入上限约束，消息部分18KB。Quick/Smart/Deep选择最近已导入消息，再按观察顺序提供；增量依据已成功处理的消息ID+修订选择未处理记录。未知时间不猜测，当前historyComplete固定false。

过大的首条消息明确拒绝；选定范围超过预算停止扩展，不为容纳后面的短消息跳过前面的长消息。预览展示selected/pending/remaining，不声称覆盖了全部历史。完整的关键事件检索、产品机会聚合及可配置预算仍待实现。

用户背景保存在原app_settings，键包含workspace/user/principal/customer哈希。读写均要求现有customers.notes.write授权，写入要求confirmed、expectedVersion与commandId，事务保存和幂等；不同客户不共享。只有Provider具有notes出站授权时才加入上下文；改背景后旧预览/缓存失效。不是已确认的AI记忆，也不替代CRM原备注。

## 认知与记忆

当前认知作为每个结构化成功Job的不可变intelligence字段持久化；历史Job即历史版本，附任务Prompt版本/来源消息修订/客户绑定/Provider上下文。下一次请求可复用同会话最近有效的非回复结果，并显式标为`prior_model_summary_not_raw_fact`。实际来源引用、Job存在性及内容哈希在发送/提交前重验。最多300项历史引用和4000字节历史摘要，超出安全边界不复用。

该机制已经提供精简认知的保存和复用，但尚不是任务书中完整的独立Snapshot版本服务：多产品机会、差异比较、跨会话统一快照及重建API尚未完成。不得将其标记为完整CustomerIntelligence实现。

模型memories沿用原Memory候选/冲突、去重、人工确认与抑制机制。没有模型直接覆盖用户档案、删除原始聊天、修改订单或创建已确认事实的路径。失败、取消、无效JSON、错误引用及输出截断不推进成功覆盖。分析提交继续在AiCore原事务边界中执行。

## 缓存及用量

有效输入键包含任务/Prompt哈希、Provider/地址/模型/生成设置及权限版本、客户资料版本、背景、已授权记忆、来源消息修订/指纹、回复要求/语言/语气和历史派生来源。相同有效输入可直接返回Job，requests=0；修改要求/消息/背景/权限会失效；force显式绕过。V2缓存最长复用5分钟；同一preview的重复启动仍保持原幂等，不因时效重复扣费。历史记录保留不等于当前答案仍可复用。时间敏感商业条件仍需发送前核实，模型不具备自动承诺权限。

用量沿用ai_jobs.usage_json、cost/currency/duration_ms及原价格快照账本，UI展示实际返回值，未知不补零；本地复用不伪装为Provider前缀缓存命中。跨任务用量聚合、缓存命中计数与完整用户统计页面尚待完成。

## 接口

沿用`chat`固定RPC、原身份和bindingVersion，不新增无认证HTTP端点。

- `analysis_models`新增copilotTasks能力枚举。
- `analysis_preview`可选task四枚举；无task兼容legacy。
- `analysis_start/job/history/cancel/delete`沿用旧契约；public Job可返回task及经过严格校验的结构化intelligence。
- `background_get`返回text/version；`background_save`接收text(≤2000)、expectedVersion、commandId、confirmed。
- Browser不能提供系统提示词、SQL、Provider Key或任意路径。

## 备份、回滚和平台限制

新数据仅在原app_settings/ai_jobs/聊天/Memory表，因此沿用已有一致数据库与完整备份机制，无Schema升级。旧Job仍可读取；来源变化后的结果沿用原有效性保护，不作为当前事实。

代码基准为copilot-v2-baseline-20261207，旧安装包不覆盖。开发只操作隔离库与新扩展目录，不更新真实Host注册或后台。旧程序不应直接打开与其不兼容的Schema；本轮没有新增Schema降级需求。当前Windows构建/测试与Chrome合成UI分开记录，真实平台DOM、真实模型语义、macOS及商店审核均未验。
