# AI聊天业务闭环

- [x] Chrome意图→受签名/加密的Protocol1请求→Service浏览器门面→ChatAnalysis→原AiCore/Provider→严格JSON校验→同事务保存结果/来源/候选记忆/检查点。
- [x] TrustedJobContext只在Service进程内创建，不从HTTP JSON反序列化。模型没有SQL、任意工具、文件路径、任务/报价/订单写入权限。
- [x] 模型结构：summary、findings（fact/inference/unknown/suggestion及来源）、reply、memories（候选及来源）。规格、金额与承诺保留原证据；结构校验不等于事实语义已验证。
- [x] 候选写入原Fly Memory，权限继承customers/chats/memory，source含会话/消息/修订；默认proposed，冲突disputed，不覆盖确认或锁定事实。接受/编辑/拒绝/过时沿用原命令及expectedVersion，冲突可回桌面比较处理。
- [x] 回复模式可选语言/语气/自定义要求，草稿可编辑/复制。返回新结果不覆盖手工修改中的草稿，需明确采用。
- [x] 运行期间取消、切会话、撤权和删除来源有单独保护；删除后不能被仍在返回的模型结果重新写回正文，用量账本保留。
- [ ] 真实WhatsApp编辑器插入没有通过账号/文档/会话/草稿全链路实机验收，因此本阶段只开放复制和手动发送。不模拟Enter或发送按钮。
- [ ] 模型质量及真实收费结果以阶段报告为准，不把页面上的可配置模型当全部供应商已联调。
