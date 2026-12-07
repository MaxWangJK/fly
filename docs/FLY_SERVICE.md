## 当前版本补充（2026-12-07）

Service1.8.2 / Schema27，订单增加可空利润确认月份，桌面握手要求27；配套旧1.8.1后台会明确提示不兼容，不进行循环重启。升级前一致快照/恢复沿用既有流程；未修改认证、权限或浏览器scope。见CRM_ORDER_20261207_REPORT.md。

# Fly Service 本地业务服务

## 1.8.1 自动备份补丁（2026-12-06）

Desktop能力backup.background.v1：POST /internal/backup/automatic排队单实例工作，立即返回状态。唯一数据库executor执行VACUUM INTO生成独立一致快照，工作isolate从该快照和受控根目录逐文件创建完整备份。原桌面WebSocket/兼容executor保持连接，不再为自动备份卸载业务页面。手动备份/恢复的维护保护仍有效；服务停止会等待正在完成的自动备份。状态由GET /v1/status的automaticBackup提供，仅desktop身份可见；不增加高频轮询。

## 当前第五阶段

Service **1.3.0** / API v1 / schema **25**，features增加`ai.business.workflow.v1`，继续原进程/唯一executor。工作流与行动不是新微服务；仅用户明确预览/确认才发送AI，页打开/历史/工作台零模型请求。任务写许可默认关闭，人工确认后走原业务事务和命令幂等；基本管理/后台常驻规则保持。

新版客户端要求匹配的workflow能力，旧1.2后台立即提示不兼容，不循环拉起。保存草稿、停旧后台再重开；须整个Release目录携带helper、SQLite、许可证。最终构建/资源与平台范围见[第五阶段报告](P1_STAGE_05_REPORT.md)。下方是前四阶段历史。

## 当前第四阶段

Service **1.2.0** / API v1 / schema **25**，features增加 `ai.memory.v1`。记忆API复用原进程及唯一executor、AIjob和认证，不额外启动常驻扫描。入口及使用见[记忆指南](AI_MEMORY_USER_GUIDE.md)、[报告](P0_STAGE_04_REPORT.md)。

如果旧schema24后台仍在运行，新桌面立即提示 `service_version_mismatch`，不反复拉起第二实例。先结束AI、保存所有窗口工作，停止旧Service并关闭旧窗口后使用完整新版目录；新helper取得锁及升级前快照才迁移。不能混用新UI/旧helper，也不能用旧exe直接回开25库。下方版本1.1.0/24描述为历史。

P0第三阶段：Service版本1.1.0，协议v1/schema24保持不变，状态新增features中的ai.business.read.v1；AI configuration提供businessAccessVersion。新增受控只读业务API见[工具文档](AI_BUSINESS_TOOLS.md)。旧后台可继续服务原功能，新UI在能力缺失时要求结束AI并手动停止旧服务、关闭重开；不强停其他窗口的未保存操作。第三阶段验收见[报告](P0_STAGE_03_REPORT.md)。

P0 第一阶段，2026-11-24。最终验收见 [阶段报告](P0_STAGE_01_REPORT.md)。不接入 AI、浏览器插件或官方业务云。

## 进程和代码

- [x] `bin/fly_service.dart` 是可独立 AOT 编译的 Dart 入口；领域/仓储保留原目录，复用 `lib/core/local_service` 和原 AppDatabase。
- [x] `packages/fly_service` 保留上一阶段无数据库的短时 health 原型。正式入口不是该原型，不能将原型的 EOF/到期退出规则应用于正式服务。
- [x] 一个规范化数据根目录一个文件锁、一个 SQLite executor。身份存入 Windows Credential Manager / macOS Keychain；发现文件只有端口、PID、协议、schema、启动时间。
- [x] 新服务仅监听 `127.0.0.1` 随机端口。不请求官方网络，不注册系统级服务，不需要管理员权限。
- [x] 桌面找已有服务并校验协议；没有服务才启动随包 helper。失败不回退为未经协调的第二个原生写连接。
- [x] 正常停止关闭请求、通知、数据库和实例锁；OS 会在进程异常退出后释放文件锁。下次连接可启动新实例，不自动重放结果未知的写操作。
- [ ] Windows 系统登录项实际注销/登录验收；macOS 构建、签名、公证、Sandbox、Keychain、LaunchAgent 和生命周期真机验收。

## 构建与使用

在仓库根目录使用固定 Flutter SDK，先完成依赖解析。正式 helper 有 SQLite native asset，使用 `dart build cli` 而非直接 `dart compile exe`。

```powershell
D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe build cli --target bin/fly_service.dart --output build/fly_service
build/fly_service/bundle/bin/fly_service.exe --root "D:/FlyData"
```

Windows 主程序目录下需有完整 `fly_service/bin` 和 `fly_service/lib`。`scripts/build_local_service.ps1` 会构建并复制该目录，之后安装器/便携包必须递归包含它。缺失 helper 时应明确报错，不能静默打开数据库。

Windows构建脚本在签名/生成摘要前使用现有Visual C++工具中的[EDITBIN /SUBSYSTEM:WINDOWS](https://learn.microsoft.com/en-us/cpp/build/reference/subsystem?view=msvc-170)调整本项目生成的helper，保留入口和原生库，使用户登录直接启动时不分配控制台。进程实测检查PE subsystem=2，再验证健康检查/单实例/重连/异常恢复；不以此冒充实际注销登录验收。终端用户不需要安装构建工具。

Windows发布脚本现已先构建helper并让桌面测试实际使用它，主程序编译后再复制完整bundle、许可证和SHA256清单；可显式传FlutterRoot覆盖固定SDK路径。复制已有bundle使用SkipBuild，不重复嵌套bin/lib。macOS提供 `scripts/build_macos_local_service.sh` 编译/复制说明，仍需在Mac完成原生签名、许可和生命周期验证。

macOS当前PRODUCT_NAME为小写fly，目录为 `fly.app/Contents/Helpers/fly_service/{bin,lib}`，在Mac上编译对应架构并签署helper及库。当前Windows环境未验证这一分发流程，不能宣称Mac可交付。

设置 → 后台服务：检查状态、重新连接/启动、停止、关闭窗口后继续运行、登录系统后启动。按2026-11-25用户追加要求，新配置后两项默认开启；首次运行选好数据目录后注册，旧显式关闭值保留。Windows使用当前用户Run项；macOS写用户LaunchAgent，下次登录生效。仅用户登录后运行，不是开机尚未登录就运行的管理员服务。

每次桌面启动更新已启用的登录项路径，适应软件升级/数据目录迁移；注册失败显示提示但不阻断本地数据使用，可以重连重试。设置中仍能关闭登录启动或主动停止服务。关窗先保存草稿再断开UI连接，默认不停止后台。异常退出后下次桌面连接按需重启，不承诺关窗期间具有系统级崩溃守护。卸载器只清理Fly自己的Run值、不删除业务数据；实际注销登录/卸载及macOS仍需原生验收。

服务连接中断显示提示并阻止继续提交；旧输入保留在现有界面。重连后应检查并重试未确认成功的操作。不要自动换回旧数据库连接或自动重发非幂等操作。

## 分阶段接管边界

客户/任务主要创建、保存与单条读取走受控 JSON API，复用旧 UUID、版本、事务和 outbox。其余旧仓储通过单独的、本机原生桌面专用 Drift 通道共享同一 executor，保持订单、文件、复盘、装柜、家庭财务和旧 LAN 逻辑。这个兼容通道权限很高，只给受信任桌面身份，不给 business token、网页、扩展或 AI。

这是减少一次性重构风险的过渡边界，不能描述为“所有旧 UI 已经摆脱 SQL”。后续按领域将旧操作迁入业务服务，移除兼容通道，禁止为未来插件复用该权限。Drift 版本固定 2.34.3，通道校验同版本。

## 维护

备份前保存笔记/复盘草稿，暂停并关闭当前桌面数据库客户端；服务拒绝存在其他桌面连接的维护请求。API 进入维护状态，等待已接收写入完成，再生成快照与文件清单。迁移/恢复先停止服务，持有根目录维护锁后操作。完成后重新连接。

当前完整备份会暂停工作区并显示加载界面；不是允许任意文件写入同时进行的热备份。自动备份仍由现有“启动至少五分钟并空闲”调度触发，未到期不会暂停界面。大文件备份耗时和跨窗口维护需继续关注。
