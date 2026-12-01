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

- [x] M1 WhatsApp候选识别/人工身份/手动导入/切换及原工具本地回归；真实网页待用户验收。
- [x] M2统一平台上下文、严格平台枚举、旧WhatsApp兼容。
- [x] M3 Messenger/Facebook/Business候选适配与多窗口歧义保护、人工身份关联；真实DOM兼容未验证。
- [x] M4独立平台原始记录/双检查点及授权内共享已确认客户记忆、来源与撤权测试。
- [x] M5沟通与文件复用、性能分析工具、主动截图保存；真实注入未验时保持关闭。
- [x] M6全量与专项失败闭环、最终静态检查、完整Windows及独立扩展包、哈希、原生文件矩阵、文档/回滚；真实平台另列未验。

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

## 最终回归与实测发现的修补

- [x] 完整全量35:01：890通过、3后端依赖跳过、3失败。启动检查点8b0516a，使用本阶段真实AOT Service。不是一次最终全量全绿；运行中收尾新增的回归另列专项，不能把重复数量相加。
- [x] 失败两项desktop_file_context_actions在900×600/640×480下，夹具在异步粘贴尚未进入进度状态时提前返回；改为等待真实数据库行及重复确认对话框，所有原始文件/复制/视图断言保留。另一项旧health原型启动编译耗尽2秒凭据有效期，改15秒启动余量并增加“不能提前于期限退出”的断言，不改正式Service生命周期。
- [x] 串行专项53通过（3:46），覆盖以上三项、文件权限/校验、截图/实际备份恢复及新增活动续期。并行启动的一次专项因在用sqlite3.dll锁未执行，未改权限/强删，随后串行通过。
- [x] 新增无冲突记忆来源换绑回归先复现freshness仍current。修复后聊天/快捷工具/行动/聊天备份迁移36通过（1:50），Memory服务/增量引擎/完整备份/界面28通过（0:42）。现在MemoryService按统一chatBindingKey复验来源渠道当前客户和绑定版本，来源换绑后失效，不改原消息/已确认事实正文，不自动AI。
- [x] Node23通过，增加旧扩展上下文监听器失效恢复、注入后指定documentId再握手、同名会话及无锚点拒绝。真实Chrome/平台仍未验。
- [x] 首轮完整文件压力采样的100MiB在持续推进中因原固定15分钟期限失败，已保留独立before_ttl_fix证据。修补为15分钟无有效推进超时＋从创建起1小时硬上限，仅成功推进的块续期，重复块/状态轮询不能无限保活；原2活动/256MiB/16KiB/每块授权和源验证保持。假时钟加真实文件回归覆盖20分钟推进可继续、空闲及硬上限过期。
- [x] 最终源码005debc重新构建Service/Host及正式Windows Release，完整443文件/ZIP全条目核验；独立扩展33文件逐项匹配。最终AOT大文件矩阵结果单列，不复用修补前证据。

原3项全量失败已在专项闭环，另新增活动TTL和来源换绑2个不同用例；闭环895个不同用例/3依赖跳过，是集合覆盖说明，不能冒称单次全量895通过。最后源码变化按专项/构建/原生矩阵验证，没有再次重复35分钟全仓运行。

### 记忆来源复验最终证据

新增单独无冲突事实反例，修补前实际freshness=current，修补后source_changed且另一渠道出站预览不含旧事实。首次追加到已有冲突事实用例时返回conflict，这是合法优先状态，已改独立无冲突用例而未修改冲突规则。最终聊天/工具/迁移备份36通过，完整Memory四组28通过。原已确认正文/锁定事实/原始消息不改写，无Schema变化、无收费调用。

## 最终工件（源码005debc）

- [x] Desktop2.0.36+72 / Extension0.4.0 / Service1.7.0 / Schema26 / NativeProtocol1；扩展ID、Host名、原配对不变。正式Flutter Windows Release增量构建45.0秒通过，analyze零问题。未签名便携开发包，不是干净Win10安装认证。
- [x] 完整目录build/chrome-6d/Windows-Dev；Windows ZIP为Fly-Chrome-6D-Windows-x64-2.0.36-build72.zip，35,685,146字节，SHA256 `434D5B77E14E6218D09C86F9CC27D18944A1DFD910D412168FAB081520292581`。443个文件及全部ZIP条目核验，4个原生包文件与33个扩展源文件匹配，无用户数据库或私钥。
- [x] 独立扩展Fly-Chrome-Extension-0.4.0-final.zip，89,533字节，SHA256 `890e665390370e6c5c3b58f752bd35cfabb52fa31188cfa2d4c8b0af8626e015`；33文件与源码/独立目录/ZIP匹配。
- [x] 安装/保留原Profile及配对/手动Host Check与必要升级/真实平台测试清单/回滚，见chrome/INSTALLATION.md。必须解压完整目录运行fly.exe，不能单独复制exe。
- [ ] Windows GUI、干净Win10、真实Chrome授权/DOM/配对/截图/下载、真实模型质量/账单及macOS尚未验证。用户要求暂停浏览器操作；草稿/附件注入关闭，人工复制/下载/平台原生附件可供用户验收。不推送、发布、部署或进入6E。

工件与测试机器可读证据：verification/chrome6d_builds.json、chrome6d_extension_package.json、chrome6d_package_verification.json、chrome6d_tests.json。原始构建/测试日志在本机.buildlog/chrome6d_*，不将临时数据或安装包提交Git。

## 最终AOT文件矩阵与资源（已完成）

- [x] 使用最终005debc工件的真实AOT Host→加密Service→真实文件/快照→16KiB原生帧→磁盘流式写入→独立整文件摘要，全部7档通过；Service/Host哈希与交付包一致。进程退出0，complete=true，stderr无错误。
- [x] 5MiB实际暂停/恢复及Host重启后恢复通过；取消保留源文件、撤权拒绝通过，剩余临时快照0。共27,826响应帧，最大22,119字节，没有放大16KiB有效载荷或跳过逐块验证。

| 大小 | 总耗时（秒） | MiB/s | 摘要及落盘 |
| --- | ---: | ---: | --- |
| 100KiB | 0.562 | 0.174 | 通过 |
| 1MiB | 3.284 | 0.304 | 通过 |
| 5MiB | 17.684 | 0.283 | 通过 |
| 20MiB | 54.409 | 0.368 | 通过 |
| 50MiB | 131.280 | 0.381 | 通过 |
| 100MiB | 264.782 | 0.378 | 通过 |
| 256MiB | 708.931 | 0.361 | 通过 |

冷启动2.146秒；10.655秒空闲采样Host/Service单核CPU均0.0%，工作集约13.1/27.5MiB；传输期间采样峰值Host约46.7MiB、Service约46.4MiB。这是隔离测试进程的短窗口采样，不是整机/桌面GUI长期性能承诺。256MiB总耗时708.931秒，其中Native往返664.468秒，是主要瓶颈；保留逐块安全检查，吞吐优化延期，不宣称本轮提速。

这不是Chrome下载/原生保存选择器/WhatsApp发送测试。真实Chrome按用户要求暂停，macOS、GUI前台卡顿及真实多平台兼容仍待验。证据为verification/chrome6d_native_file_profile.json；修补前100MiB期限失败证据单独保留before_ttl_fix文件，不能与最终成功混淆。

## 交接与停止边界

- [x] 生产源码005debc，本地验收标签chrome6d-verified-20261201指向该代码；最终文档/证据另行本地提交，不推送。基准chrome6d-baseline-20261201及中间检查点保留。
- [x] 无Schema变化；代码回滚、完整旧工件、备份和限制见chrome/INSTALLATION.md。旧6C缺少来源换绑保护，回滚后暂停聊天派生记忆分析/复用，不用旧Schema25程序打开26库。
- [x] 原用户Service/Host/注册/Profile/凭据及官网/独立书稿未改动；测试使用隔离根/临时凭据并清理，收费Provider调用0。阶段结束，不自动开始6E。
