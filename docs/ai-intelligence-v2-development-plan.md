# Copilot / AI Intelligence V2 实施计划

基准821ee8b / copilot-v2-baseline-20261207，Service1.8.2、Schema27。统一需求见chrome/COPILOT_V2_IMPLEMENTATION_PROMPT.md。

## 已确认的复用点

- [x] ChatAnalysis已有受控prepare/start/commit、60消息/24KB边界、Job历史、原始修订校验、增量检查点、取消与并发幂等。
- [x] BrowserChatService与Bindings已有账户/平台/主体/客户绑定及逐次scope检查；AiCore已有Provider/OS Vault、实际Token/费用记录；Memory已有提案、来源失效和人工确认。
- [x] BrowserPhrases、BrowserActions及桌面文件浮窗已有服务能力；不恢复浏览器内存文件传输路线。
- [x] 原extensions/fly-chrome已删除，fly-chrome1/2为用户保留目录。新extensions/fly-copilot从Git已验证源码建立，不覆盖这三处工作区状态。

## 顺序和验收

- [x] A：5158行参考材料整理、去重及冲突裁决；本地基准标签。
- [x] B1：四任务Prompt注册、严格结构、上下文边界、现有分析端到端接入；legacy请求继续兼容。不得仅创建未使用资源。
- [x] B2首步：Job内精简认知派生复用、历史来源有效性、5分钟缓存、候选/错误不推进覆盖，Schema27不变。
- [ ] B2完整：独立版本/差异/重建API、多产品机会、跨会话认知及统计管理。
- [x] C首步：三任务侧栏、圆形入口样式、主动文本采集统计、背景保存及模型notes授权、双语回复与本机历史/实际用量展示；三组隔离UI通过。
- [ ] C剩余：可靠身份自动匹配/未入CRM会话、短语层级、快捷跟进和远程JSON适配。
- [ ] D：80原创策略、检索、桌面管理及导入导出/备份；实数统计，不以计划代完成。
- [x] E首步：最终35项相关Flutter/42项Node通过，analyze零问题，Service1.9.0及458文件独立Windows开发目录、隔离AOT/Host/UI验证。
- [ ] E最终：全量需求回归、完整安装器/手机与真实平台/Provider验收。

## 迁移与风险

首个模块复用ai_jobs.options_json、原chat分析表及Memory，不新增Schema。每次授权/提交复验来源、客户绑定、Provider和记忆版本；旧分析按原协议仍可查询。Prompt变更通过独立版本/哈希隔离缓存。未添加CRM的会话不能直接塞入原有NOT NULL customer_id，需单独评估渐进兼容方案并测试后实现。远程JSON只按固定数据Schema校验，无eval/远程JS，无自动上传或部署。真实浏览器操作继续暂停；普通测试零付费请求。
