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

## M1–M4 本地验证

四平台身份参与绑定键和会话 ID，省略 platform 的旧请求仍归 WhatsApp。Service1.7.0 在 status 声明 chatPlatforms；扩展在缺少平台能力时拒绝新平台，不误用旧 WhatsApp。Schema26 不变。人工导入明确不表示识别真实账号；Meta 多聊天需先聚焦，候选结构未匹配则返回结构错误。

联合 chat_history/browser_actions/browser_quick_tools/browser_file 共40项通过（154秒）；新增跨平台3项最终通过，涵盖同摘要平台隔离、双检查点、候选不共享/确认后共享、跨渠道来源复验、重绑定/删除/撤权。首轮2项测试假设错误：记忆候选变更使原预览失效、删除必须 all:true，修正后3项通过。Node18通过。均为合成隔离库/DOM，不调用Provider，不是原生Chrome或真实账号验收。

## M5 截图与通信边界（实现）

工具栏 Popup 用户点击截图，以 activeTab 调用 captureVisibleTab；内容只驻留有界 worker 内存60秒，session 仅时间戳。侧栏预览、数字裁剪、命名、文件夹或当前已绑定客户、最终确认后，以16KiB哈希分块导入原 ManagedFileStorage/Repository。新增 files.screenshots.write 默认不授予；不复用 AI 媒体权限、不创建 AI Job。客户目标在保存事务前重新检查绑定版本；撤权、换客户、删除目标会拒绝。7MiB/8192边长/24MP上限、5分钟上传TTL、一份有界上传、事务和幂等回执，Schema不变。

cross_file0.3.5+5由既有间接依赖改为锁定直接依赖，BSD-3-Clause许可证随工件复制；移除纯IO存储文件对Flutter file_selector导出的依赖，CLI复用同一导入组件，不另建文件库。

截图+跨平台专项首轮4通过2失败：实际发现XFile.fromData的IO实现忽略name，改为同时指定已验证的path；另一个是测试对同步scope_required未包装Future。修复后6项通过。Node20通过。后续全量需再次验证最新幂等增强。

文件传输暂保留6C的16KiB帧、每块权限/文件/绑定检查、流式落盘；将实测AOT分阶段采样，优化留到6E，避免在本轮扩大帧或缓存跨撤权句柄。此处不能声称文件吞吐已经提升。草稿/附件注入仍关闭，只允许复制、下载及平台原生手动附件。

## 收尾复验（尚未最终打包）

- [x] 最新截图/浏览器桥接专项10项通过（28秒），含客户版本变化拒绝、完整业务备份实际恢复到另一新目录、幂等、原响应加platform的断言更新。恢复测试产生多数据库实例debug提示，目标是两个不同隔离目录，不是共享库多写。
- [x] Node21项通过，所有根JS语法检查通过，最新Dart analyze零问题。UI固定双语标签按浏览器语言显示，不处理业务/模型正文；Quick上下文失效键补platform。
- [ ] 第一次全量被环境中断，日志最后14:31为417通过/1失败，无结束记录；唯一已记录失败是旧绑定响应断言未包含新增platform，修正后桥接专项通过。本轮需要重新完整运行，不把417当完成总数。
- [ ] 第一次AOT分阶段文件采样被中断：100KiB/1/5/20/50MiB成功，100MiB只落盘部分，256MiB未开始；不能宣称全矩阵通过。原始日志保留，重新测试采用新独立根和临时凭据。

原用户Service位于E:\workSpace\Windows-Dev，旧Host位于build/chrome-m1，均未停止/替换。后台长测试中断不代表用户真实网页失败；测试不操作Chrome或真实账号。最终包与完整回归另列后续实际结果。

### 同名会话保护

6d.2不再仅凭标题和标题节点复用会话令牌：比较当前限定区域的公开DOM线程/消息元数据、编辑器和区域对象，提示只保留在页面内存，不返回worker或诊断；空白/不可确认区域转手动模式。明确覆盖同标题、同节点但不同会话的回归，稳定WhatsApp联系范围内新增消息不会因消息ID后缀变化切错客户。无可靠线程信息时，虚拟列表变化可能要求重新确认，安全拒绝优先。最终Node22项通过，仍不是实际网页兼容验收。
