# Fly AI Core 实现结构

日期：2026-11-25。源码位于 `lib/core/ai/`，Flutter 界面位于 `lib/features/ai/presentation/`。独立本地 Dart Service 仍是唯一数据库拥有者，没有增加云网关或新进程。

- [x] `ai_types.dart`：请求、事件、能力、模型、用量、取消及安全错误。Provider 普通生成通过相同 Stream 接口返回一个或多个事件，网络 DTO 不流入客户仓储。
- [x] `provider_adapter.dart`：HTTPS、SSE、Responses、Chat、原生 ASR/TTS、multipart。协议共享传输，不强塞所有参数。超时取消关闭连接；无证书绕过、重定向携带密钥或自动重试。
- [x] `model_registry.dart`：注册表与任务能力检查。模型不兼容在发送前失败。
- [x] `ai_core.dart`：配置、路由、授权、上下文、预算、持久任务、并发、取消、附件和历史。默认仅使用明确输入及主动选择文件，没有数据库检索/工具执行。
- [x] `ai_credentials.dart`：复用第一阶段 OS vault，按数据目录、服务商、规范化接口地址隔离。读 API 只返回 hasKey；切换地址不会自动取到原地址密钥。
- [x] `ai_repository.dart`：复用服务同一 AppDatabase，不直接开 SQLite 连接。AI 表不进入现有同步白名单，家庭财务不进入上下文。
- [x] `ai_api.dart`：只允许受认证的 desktop 身份调用。business token、带 Origin 的网页和未授权程序不能调用；未来扩展必须另做明确 scope，不能直接发 desktop 凭据。

## 状态与持久化

`queued → running → succeeded / failed / cancelled`。进程再次打开把遗留 queued/running 标成 interrupted，不重发。流式约250ms保存一次 partial；终态事务保存结果、用量与对话。失败的文本保留在 job；已经收到的合成音频保留 partial 消息引用，可查看、导出和随对话删除，不作为完成的助手回复加入后续上下文。终态写库失败会在下一次启动显示 interrupted，不能认为已成功持久化。

requestId 使用 UUID，同一 ID/请求 hash 返回原 job；同 ID 不同内容拒绝。重新生成产生新 ID，保留原结果；后续发送时排除最后一组待重生成的问答。模型推理片段不混入最终回复、不持久化。本机幂等无法保证第三方绝对只计费一次。

终态持久化失败明确显示LOCAL_STORAGE_ERROR及persisted:false，当前会话内保留结果供复制，阻止继续产生新的收费请求；重启将数据库中最后的partial标interrupted，不伪称完整保存。费用凭证另存ai_usage_ledger，删除对话不抹掉预算账目，也不保留对话正文。

## 本地 API（认证头与第一阶段相同）

| 路径 `/v1/ai/` 下 | 方法 | 作用 |
| --- | --- | --- |
| configuration | GET / PUT | 非秘密配置；模型、路由、提示词、价格、预算 |
| providers/{id} | PUT | 设置服务商、单次写/删密钥；不读取密钥 |
| providers/{id}/models | POST | 模型列举，非生成测试 |
| attachments | POST | 文件字节上传到本机受管目录，不能给任意磁盘路径 |
| attachments/{id} | GET / DELETE | 明确查看/导出，或删除未被对话使用的草稿附件 |
| requests | POST | 验证授权、落库后返回 job；异步执行 |
| requests/{id} | GET | partial、状态、实际模型、用量及错误 |
| requests/{id}/cancel | POST | 停止本机消费与网络连接 |
| requests/{id}/correction | POST | 另存语音识别修正版，原 job 内容保留 |
| conversations | GET | 本地历史 |
| conversations/{id} | GET / DELETE | 查看或删除本地对话及其独占附件 |
| usage | GET | 本机用量账目；不包含输入正文和密钥 |

所有响应沿用 `{data: ...}` / `{error:{code:...}}`。AI 输入保留原对话角色；不能调用任意 SQL、shell、客户修改或文件系统路径。服务端验证目标服务商、地址、附件 ID 和是否包含历史，界面每次发送显示实际目标与费用提示。

上游是 SSE，桌面当前每500ms只在请求活动期间查询本机 job；关闭助手取消轮询，服务仍保存已由用户启动的请求。没有新增跨网络推送。

## 维护与边界

- [x] 备份维护不接纳新 AI 命令，并等待短请求写入结束；有活动 AI job 时拒绝备份，提示先停止/等待。停止服务先取消 AI，再关闭数据库。
- [x] 输入附件和合成结果位于 `attachments/ai/{UUID}`；不使用用户文件名作磁盘路径。数据库/完整备份差异保持第一阶段定义；恢复到其他电脑不恢复 OS 密钥，用户重新配置。
- [ ] 真正的大量历史分页、性能压测、Provider 重试计费对账、凭据跨目录安全重绑定留待验证/增强。
- [x] OpenAI TTS采用现行Realtime协议做单次文字合成：独立输入，无麦克风/通话/工具/历史，结束关闭连接，PCM包装WAV。不是常驻语音会话。
- [ ] TTS独立内置播放界面未开发，可导出本机WAV；真实语音服务效果未验证。
