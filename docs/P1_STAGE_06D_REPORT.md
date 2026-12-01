# Chrome Stage 6D 实施与验收

本地日期2026-12-01，基准bb5b278 / chrome6d-baseline-20261201。用户最新要求暂停读取真实WhatsApp和操作Chrome，先实现可测试工件。本轮不操作真实Profile/注册/原安装/用户后台，不调用收费Provider，不推送或部署。原官网和独立书稿保留。

## 根因等级

- [x] 源码确认：清单仅activeTab，无optional_host_permissions；没有持久站点访问入口。打开Side Panel不等于得到目标站点访问权。
- [x] 源码确认：executeScript及通道异常统一page_permission，错误混淆；只支持web.whatsapp.com；DOM只取#main header span[title]，没有结构诊断和分平台状态。
- [x] 源码确认：action有default_popup，但当前没有onClicked监听，不属于“popup阻止onClicked”的冲突；应保留popup，不能误判为唯一根因。
- [x] 源码确认：现有Side Panel使用所在windowId查询活动标签，方向正确；当前轮补权限、documentId/活动页/站点复验与结构化错误。
- [ ] 真实账号运行根因未闭环验证。前两轮Computer Use无法可靠确认URL而被工具中止，本轮按用户要求不再重试真实浏览器。

## M0网站授权与运行修复

- [x] 清单0.4.0按WhatsApp/Messenger/Facebook/Business Inbox分四个optional host origins；不申请all_urls、cookies、debugger或tabs。Business主机授权在浏览器是整主机，实际适配仅/latest/inbox路径。
- [x] Popup与Side Panel新增明确授权/撤销/打开网站/重新检查及脱敏诊断；可信click同步调用permissions.request，不以本地布尔值假装授权。拒绝不反复弹窗，Service授权及AI授权分别提示。
- [x] 当前窗口活动标签、站点真实contains、ISOLATED脚本执行、documentId/frame/二次权限和活动页复验；有界已有握手尝试和一次注入，状态区分未授权、限制、未登录、未选聊天、结构变化、歧义及旧页。观察不读取消息正文，正文仍需主动选中/预览。
- [x] 紧凑顶部、正常可读按钮和四个主导航，缺省会话不显示巨大空卡；已有Service/配对/原文件与AI工具保留。新增语言映射，后续完整i18n仍需M6核查。
- [x] Node16项通过（原14及新增2项），涵盖域名/HTTPS/业务路径、未授权不注入、授权后初始化、限制与切页重验、撤权及网页伪造来源拒绝；权限API为模拟，不能声称Chrome原生授权窗口已验。
- [ ] M0真实Chrome权限/真实账号验收由用户完成。本轮不操作用户浏览器。

修复包只改扩展即可先测WhatsApp权限/诊断，配合6C Service1.6.0/原Host/Schema26，不需重配对或迁移。Messenger/Facebook完整业务需后续新Service能力，不能把M0选择器候选当真实平台支持。

## 后续清单

- [ ] M1 WhatsApp识别/人工身份/手动导入/切换及原工具回归。
- [ ] M2统一平台上下文、严格平台枚举、旧WhatsApp兼容。
- [ ] M3 Messenger/Facebook/Business候选适配与多窗口歧义保护、人工身份关联。
- [ ] M4独立平台原始记录/双检查点及授权内共享已确认客户记忆、来源与撤权测试。
- [ ] M5沟通与文件复用、性能分析、主动截图保存；真实注入未验时保持关闭。
- [ ] M6新全量/静态/专项/完整Windows及最终独立扩展包、哈希、文档/回滚。

官方依据：[Chrome权限](https://developer.chrome.com/docs/extensions/reference/api/permissions)、[Side Panel](https://developer.chrome.com/docs/extensions/reference/api/sidePanel)、[Action](https://developer.chrome.com/docs/extensions/reference/api/action)、[WhatsApp条款](https://www.whatsapp.com/legal/terms-of-service)。Chrome网站许可不替代平台自动收集许可，自动历史滚动/内部Store/私有接口/自动发送关闭。
