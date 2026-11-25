# Fly Service 本地业务服务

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

Windows发布脚本现已先构建helper并让桌面测试实际使用它，主程序编译后再复制完整bundle、许可证和SHA256清单；可显式传FlutterRoot覆盖固定SDK路径。复制已有bundle使用SkipBuild，不重复嵌套bin/lib。macOS提供 `scripts/build_macos_local_service.sh` 编译/复制说明，仍需在Mac完成原生签名、许可和生命周期验证。

macOS当前PRODUCT_NAME为小写fly，目录为 `fly.app/Contents/Helpers/fly_service/{bin,lib}`，在Mac上编译对应架构并签署helper及库。当前Windows环境未验证这一分发流程，不能宣称Mac可交付。

设置 → 后台服务：检查状态、重新连接/启动、停止、关闭窗口后继续运行、登录系统后启动。后两项默认关闭，仅在用户启用后持久化。Windows 使用当前用户 Run 项；macOS 写用户 LaunchAgent，下次登录生效。没有暗装管理员服务。

服务连接中断显示提示并阻止继续提交；旧输入保留在现有界面。重连后应检查并重试未确认成功的操作。不要自动换回旧数据库连接或自动重发非幂等操作。

## 分阶段接管边界

客户/任务主要创建、保存与单条读取走受控 JSON API，复用旧 UUID、版本、事务和 outbox。其余旧仓储通过单独的、本机原生桌面专用 Drift 通道共享同一 executor，保持订单、文件、复盘、装柜、家庭财务和旧 LAN 逻辑。这个兼容通道权限很高，只给受信任桌面身份，不给 business token、网页、扩展或 AI。

这是减少一次性重构风险的过渡边界，不能描述为“所有旧 UI 已经摆脱 SQL”。后续按领域将旧操作迁入业务服务，移除兼容通道，禁止为未来插件复用该权限。Drift 版本固定 2.34.3，通道校验同版本。

## 维护

备份前保存笔记/复盘草稿，暂停并关闭当前桌面数据库客户端；服务拒绝存在其他桌面连接的维护请求。API 进入维护状态，等待已接收写入完成，再生成快照与文件清单。迁移/恢复先停止服务，持有根目录维护锁后操作。完成后重新连接。

当前完整备份会暂停工作区并显示加载界面；不是允许任意文件写入同时进行的热备份。自动备份仍由现有“启动至少五分钟并空闲”调度触发，未到期不会暂停界面。大文件备份耗时和跨窗口维护需继续关注。
