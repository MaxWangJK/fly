# Facebook及Business Inbox 6D兼容范围

- [x] www.facebook.com、business.facebook.com分开逐站授权。Business仅 /latest/inbox 及子路径参与适配，Chrome主机授权仍涵盖business整个域名。
- [x] 仅可见聊天语义区域；不扫描feed、联系人、页面账号列表。多聊天候选需聚焦，不确定则明确歧义/结构错误。facebook和facebook_business是不同严格平台值。
- [x] 用户人工核对平台账号、联系人/线程标识并选择Fly客户；共用受控历史/分析/文件/快捷工具，不新增平台数据库。
- [ ] 真实个人聊天窗口、商户账号/不同收件箱模式未验证，候选不等于正式Meta API集成；不保证所有Inbox布局可读取。不能可靠识别时用手动导入。
- [ ] 输入框填入、原生附件注入、平台发送一律关闭。

参阅[Meta关于未经许可自动收集的说明](https://about.fb.com/news/2021/04/how-we-combat-scraping/)。本阶段无反检测、批量私有接口或自动发送；正式发布前需独立政策审查。
