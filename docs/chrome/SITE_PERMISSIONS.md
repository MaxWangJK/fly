# 网站连接与三层授权（Stage 6D）

- [x] 四个 optional origins：web.whatsapp.com、www.messenger.com、www.facebook.com、business.facebook.com；用户逐站点击“授权访问”，可信扩展页面直接调用 Chrome permissions.request，读取 contains 实际结果，撤销调用 remove。
- [x] 没有 all_urls、cookies、debugger、浏览历史权限。Business授权粒度是整主机，运行适配限制 /latest/inbox 及其子路径。
- [x] Chrome网站许可、Fly业务scope、Provider/地址级出站许可互不替代。仅连接Service不能读取网页，仅网站授权不能读取文件或付费调用模型。
- [x] 拒绝不循环弹窗；撤销后按session记录的tab/document发dispose，清理监听与本扩展入口，下一次操作重验权限及上下文。不删除已有本地聊天或客户。
- [ ] 当前环境原生授权弹窗、企业策略、扩展重载及真实账号恢复交由用户测试；用户要求暂停操作其Chrome。

初次：在目标标签页点工具栏Fly→网站连接→对应站点“授权访问”→同意原生确认→刷新原网页→侧栏“检查当前会话”。单独扩展更新即可测试授权，不必重新配对。可在网站连接中撤销并复制诊断。普通网页Quick Capture和主动截图仍用activeTab临时授权。

依据：[Permissions API](https://developer.chrome.com/docs/extensions/reference/api/permissions)、[Side Panel API](https://developer.chrome.com/docs/extensions/reference/api/sidePanel)。侧栏显示/隐藏由活动页设置；Chrome要求用户手势，Fly不承诺跳转到网站时能无手势自动展开。
