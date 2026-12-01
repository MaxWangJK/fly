# 跨渠道客户、聊天与记忆

- [x] 四平台白名单 whatsapp/messenger/facebook/facebook_business；缺省仅whatsapp，任意其他字符串拒绝。平台、人工确认的账号摘要、会话摘要、浏览器principal参与隔离。保留原WhatsApp算法/旧ID，不以同名推断同一客户。
- [x] 用户在各渠道分别确认并绑定同一Fly客户；chat_channels仅显示当前principal、客户及仍有效绑定的渠道，最多20项，不泄露其他客户会话。
- [x] 七张既有Schema26聊天表复用，每会话原始记录、去重/修订、capture/analysis双检查点独立。渠道切换不推进另一渠道检查点，也不混入另一渠道原文。
- [x] 按原Memory权限共享同一客户已确认的记忆；候选、其他客户/Provider/撤权来源不可越界。AI上下文及费用仍逐批预览和确认，无自动调用。
- [x] chat_sources仅显式1–3个来源ID，在本机按workspace/user/principal/客户及每个来源平台的当前绑定重新核对后返回来源正文。重绑定、来源删除、浏览器撤权阻止旧来源复活。
- [x] 跨平台隔离/确认记忆共享/缓存失效/删除/重绑定的3项隔离测试通过；不使用真实客户，不进行收费调用。
- [ ] 真实渠道端到端和模型质量由用户后续验收。

没有数据库迁移；旧Service1.6不能处理新增platform参数。扩展先读status.chatPlatforms，新渠道缺能力时提示升级；旧WhatsApp授权修复可单独更新扩展先测试。

来源freshness也验证当前渠道绑定客户/版本；重新绑定到其他客户会使旧渠道派生的无冲突已确认记忆变为source_changed，缓存/出站预览不再复用。统一键算法保留旧WhatsApp；新增隔离反例先失败后修复，原聊天/记忆/备份专项通过。
