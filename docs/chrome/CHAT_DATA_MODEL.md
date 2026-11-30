# 本机聊天数据模型

- [x] 正式数据库26，仍由原Drift/SQLite单一executor管理；七表沿用AI/记忆手写增量Schema方式，不复制生成代码、不进入旧LAN同步白名单。

|实体|用途|
|---|---|
|chat_conversations|本地workspace/user、浏览器principal、平台/账号/联系人摘要、真实客户ID、绑定版本、删除抑制|
|chat_messages|本机UUID、可靠平台ID或保守来源身份、当前修订/内容指纹、原始文字/未知字段、来源/适配器/观察时间|
|chat_message_revisions|每次实际观察到变化的不可覆盖版本及来源JSON；DOM消失不认作删除|
|chat_capture_sessions|事务内批次回执、请求摘要、真实保存数量和partial状态|
|chat_capture_checkpoints|成功持久化范围、消息锚点/版本、连续性/缺口；不表示服务器全部历史|
|chat_analysis_checkpoints|成功Job、版本化上下文指纹、明确处理的消息集合|
|chat_analysis_sources|Job与消息/修订的精确关联；失败/取消/无效输出不新增|

- [x] 帐号/会话均来自用户人工核对的国际号码摘要；名称不作为身份。principal包含固定扩展ID+原随机Profile，不跨Profile自动恢复敏感页面状态。
- [x] 原app_settings绑定、OS授权、AI Job、记忆及业务ID保留。会话按真实客户隔离，换绑不会把A的聊天交给B；重新人工确认同一客户可以恢复其本机历史，绑定版本改变会使旧分析失效。
- [x] 未知发送者/时间/方向保留null或unknown。附件仅有限名称/MIME/大小/可用性元数据，不下载实体或读取平台凭据。
- [x] 25→26升级前SQLite Backup API一致快照；原Service根锁/独占连接及失败恢复不变。隔离升级/故障注入、25快照实际恢复和完整聊天备份还原通过。
- [ ] 不宣称所有平台消息编辑/撤回均可发现；无可靠平台ID的修改可能作为新来源保留，用户需审核。

API Key不在七表、普通配置或备份。不能使用schema25旧程序打开26库；降级需在隔离目录恢复升级前快照，且后续新增聊天不会出现在旧快照。
