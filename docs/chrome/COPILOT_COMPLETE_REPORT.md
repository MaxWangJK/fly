# Copilot 联系人、工作工具与测试包交付报告

日期：2026-12-07。基准：86c2fd5，回滚代码标签copilot-v2-contact-baseline-20261207。
目标版本：Desktop2.0.39+75 / Service1.10.0 / Extension0.7.0 / Schema28 / Host1.1.0（Schema26/27/28）。

## 本轮功能

- [x] WhatsApp公开国际手机号标准化，客户/联系人phone/whatsapp精确唯一匹配，重名不参与匹配；重复号码不自动绑定，原删除客户不复活。
- [x] Meta公开thread路由/Business Inbox selected_item_id与个人profile ID分型保存。隐藏本机身份映射到真实CRM客户，不把thread误标为个人ID。
- [x] LID不是号码。用户点击获取时可尝试打开公开联系人资料，资料更新证据与原会话根/header/peer逐次核验；旧同名抽屉不能盲目信任。无可靠公开身份时使用手动降级。
- [x] 未入CRM联系人本地保存会话、原文修订、背景、AI Jobs和分析。显式新增到Fly才创建客户，默认平台分类/用户选择分类；命令回执防重复与命令串用。
- [x] 加入CRM沿用会话ID和原消息，旧背景复制且原副本保留；跨联系人来源查询隔离；旧分析显示为历史快照，不自动作为当前缓存。
- [x] 短语文件夹最多4层/100目录，命名、移动、防环/子树深度、版本、非空删除保护；短语分类关联目录，可编辑/移动/复制，变量需要明确填写；旧短语分类兼容。
- [x] 四个跟进预设为3天、1周、2周、1个月，可信侧栏确认后通过原任务仓储创建任务，同命令重放不重复。月末按下月有效日期处理。不自动发消息或改金额。
- [x] 当月同workspace/user/browser principal跨任务汇总，分别统计已知输入/输出/思考/API缓存Token、缺失用量、任务成功/失败、耗时和分币种费用；不同币种不直接相加。任务数不冒充已确认网络次数，未知费用不记0。
- [x] 本机结果复用计数独立保存，90天有界；删除分析正文保留无正文用量回执，不清除实际调用记录。0.7以前已清空归属的旧Job不能恢复归属，响应coverage明确边界。
- [x] 用户Prompt为每任务写作/商业偏好，不允许改安全规则或JSON Schema；expectedVersion+幂等，保留5个历史版本，可恢复到编辑框再保存；变化使旧预览/缓存失效。
- [x] 比较本会话两个成功版本，逐字段overview/findings/intelligence/reply/memories；长内容按单条分页，保留完整字段及来源，不截断伪装完整。旧Profile/背景/Prompt可作为历史比较，Provider权限/目标、Memory版本、原文修订/删除仍严格复验。
- [x] 新侧栏为分析/回复/短语/背景，保留原桌面文件浮窗、明确采集和出站确认、减少动画偏好；未恢复浏览器文件内存传输或直接发送。

## DeepSeek接口和真实验证

- [x] 按[官方Create Chat Completion](https://api-docs.deepseek.com/api/create-chat-completion/)核实：`user_id`属于请求JSON Body，不是HTTP头。Service自行生成workspace/user匿名SHA256，不使用姓名、邮箱、手机或Key，调用方无法随意提供该内部参数。
- [x] 系统安全凭据及独立合成数据，关闭回显的stdin输入Key，包/源码/Git无Key。不改真实数据/浏览器/后台注册；测试结束凭据及数据已删除。
- [x] 本轮实际5次调用：首次快速600 token截断；调整快速Prompt和1600上限后，快速回复1084输入/373输出约4.8秒，智能分析1060输入/1200输出（API缓存128）约11秒。完全相同快速输入本机命中，新增请求0。
- [x] 首轮深度思考返回结构无效，已被严格校验拒绝；单独合成深度再验成功，1109输入/1710输出，其中思考635，约13.4秒。没有自动重试；深度任务不强制生成可发送回复。
- [ ] 不是一次全绿或完整商务语义验收。模型仍可能输出无效结构，需要用户明确重新发起；失败也可能计费，不推进成功分析覆盖。费用未知，未验证真实账单。其他Provider真实调用未验。

证据：`docs/verification/copilot_complete_live_truncated_20261207.json`、`copilot_complete_live_20261207.json`、`copilot_complete_deep_diagnostic_20261207.json`。不含Key或真实客户正文。

## 数据迁移与安全

- [x] Schema28只调整本地chat_conversations.customer_id允许NULL，并新增copilot_cache_usage；原业务表/ID/关系、同步协议不变。
- [x] 使用原唯一executor、升级前SQLite Backup API一致快照、升级事务与foreign_key_check。真实Schema27 NOT NULL+子表迁移/失败恢复、25升级及完整备份恢复均隔离实测。
- [x] 只loopback可信桥接、细分scope和绑定版本、原Provider出站权限/确认；不提供SQL、路径、内部Store、自动发送或官方业务上传。
- [x] 无新增第三方运行时依赖；复用原Dart/Flutter/Drift/SQLite/浏览器Native Messaging，安装包携原许可及原生依赖。
- [ ] 生产库未升级；回滚先停止新后台，恢复升级前完整数据备份配套旧程序。代码回滚不等于Schema28自动降级。

## 验证

- [x] 主相关回归76项通过（聊天/跨平台/任务协议、AI Core、权限、短语、联系人、迁移和实际备份恢复），最终Node45项通过。
- [x] 真实Flutter静态检查候选源码零问题；后续回执收尾另作专项和最终检查，结果以交付记录为准。
- [x] 手动兼容界面先前24张测试通过；最终自动身份/短语/跟进/用量为3组30张截图（同名截图被新版替换，不是54张独立最终工件）。280/380/600宽、浅/深色、中文/英文均无横向溢出或页面异常。合成DOM/传输夹具不是平台实机验收。
- [x] 收尾回执28项和历史兼容7项通过；共77个不同相关用例闭环，非一次77项全绿。最终analyze零问题、Node45项通过。
- [x] 正式AOT Service独立生命周期与100条原生Host/SQLite链路通过；457文件完整安装载荷逐条哈希/编译器清单核验，44文件插件ZIP CRC和内容逐条对照通过。
- [x] Windows安装EXE2.0.39+75约22.36MB，插件0.7.0约126KB；未执行安装，无APK更新。
- [ ] 真实WhatsApp/Facebook页面及本人账户可靠识别、原生附件投递、新电脑/干净Win10、macOS和Android未验；未操作真实Profile或自动安装。

## 代码与复用

主要修改：lib/core/chat/{chat_schema,chat_repository,chat_analysis,chat_background,copilot_preferences}.dart；lib/core/local_service/{browser_contact_resolver,browser_chat_bindings,browser_chat_service,browser_analysis_management,browser_phrase_folders,browser_phrases}.dart；AiCore与Provider适配；bin/fly_chrome_host.dart；extensions/fly-copilot；resources/ai/copilot及测试/构建工具。

仍复用正式Service、唯一数据库executor、AiCore/Job/Usage/Memory、现有客户与任务仓储、旧短语和桌面文件浮窗。没有另起AI执行器/CRM数据库/传输通道。

## 明确未完

- [ ] 本人平台账号的可靠公开识别；现在本机浏览器作用域仅是本机隔离标识，不能宣称账号认证。LID-only及无公开稳定ID仍需手动核实。
- [ ] 未自动采集两个月完整历史，不自动滚动或读取未加载文字；不识别附件正文，不发送消息。
- [ ] 更大总任务书中的独立Snapshot重建、多产品机会、远程适配JSON、80原创策略/桌面管理不在本轮已完范围，原计划仍保留未完成。
- [ ] 无自动推送、安装、发布、官网部署或下一阶段开发。

安装与用户验收见[COPILOT_COMPLETE_TESTING.md](COPILOT_COMPLETE_TESTING.md)。

## 最终交付与已知环境边界

- [x] 安装器：`dist/Fly-Setup-2.0.39-build75-20261207.exe`；插件：`dist/Fly-Copilot-0.7.0-20261207.zip`。`docs/verification/copilot_complete_builds.json`记录版本/大小/SHA256和全部测试口径。
- [x] 冷启动3374ms，后台Working Set 29,315,072字节（约28MB）、Private Bytes 23,990,272；10,293ms空闲采样单核CPU0.0%，异常恢复2222ms。本机隔离样本，非其他电脑性能保证。
- [x] Native Host和Service各带原生库、LICENSE/NOTICE；没有API Key、用户数据库或真实聊天。安装包保持原用户级安装策略和Win10最低版本。
- [ ] 非交互执行首次原生Host验证遇到Windows安全凭据读取异常；相同Host在交互终端复核通过，根因未完全定位。打包脚本使用当前PowerShell运行，旧版PowerShell缺少命令的封装失败已修正。
- [x] 本地代码检查点与回滚标签保留；不推送、不安装、不注册真实浏览器，不进入下一阶段。
