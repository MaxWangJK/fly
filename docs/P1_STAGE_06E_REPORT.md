# Chrome Stage 6E 实施报告（进行中）

基准8bec5e5 / chrome6e-baseline-20261201；用户要求见chrome/STAGE_06E_REQUIREMENTS.md。原生产代码005debc，Schema26/Protocol1不变。真实Chrome/Profile操作仍暂停，不停止原服务、不改注册/凭据、不自动收费/发送、不推送/部署。

## M0 实际运行诊断

- [x] 只读CIM/注册确认Desktop与Service位于E:/workSpace/Windows-Dev，两者实际工件SHA256与6D最终构建一致，确认Desktop2.0.36+72/Service1.7.0。
- [x] 注册及运行Host仍在build/chrome-m1，独立只读ping只有protocol1/host_ready，无fileBridge或quickTools。不是“最新版文件不存在”，是原注册没有随新包切换。未启动Chrome、未修改原注册或停止原进程。
- [x] 源码证实Worker文件RPC先检查Host fileBridge=1；旧Host正是在这里被拒绝。另存在把响应校验失败统一显示为version_mismatch的问题，已分离invalid_response/host_update_required/service_update_required/scope_required。
- [ ] 无真实DOM诊断证据，不能确认用户真实WhatsApp拒绝原因。源码仅固定#main/header span和强制身份锚点；新增语义限定会话候选及标题后备定位，无锚点保留标题并仅允许临时可见文本预览，不建立业务上下文/保存/AI/Memory。

## M1 第一轮修复

- [x] Node26通过（1.52秒），新增语义候选、无身份锚点不发绑定token、脱敏结构计数、错误分类及Host版本字段测试；原同名/切页/精确documentId/旧上下文恢复保护保留。初轮23通过/2旧错误分类断言失败，改为新预期invalid_response后26通过，无业务断言删除。
- [x] 固定SDK格式化Host后analyze零问题（121秒）；首次普通权限格式化已完成但SDK工具日志写入被沙箱拒绝，随后授权运行正常。无依赖升级。
- [x] 独立M1修复包build/chrome-6e/Fly-Chrome-Extension-0.5.0-M1.zip（最终摘要需以重包证据为准）。保留public key和固定ID，不需卸载或清Profile；原Service1.7可用，文件仍须用户升级原旧Host；本包不声称可以仅靠扩展替换旧Host。
- [ ] 原生Chrome权限/DOM/临时预览UI实测、升级脚本与完整Windows尚未完成。本阶段继续M2–M7，不能将M1包标成6E最终交付。

运行证据：verification/chrome6e_runtime_baseline.json。真实Provider调用0。
