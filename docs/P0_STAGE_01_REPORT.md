# P0 第一阶段实施报告

日期：2026-11-24。状态：**开发与最终验收进行中**。此处只记录实际结果，最终检查未完成前不能称为阶段已全部通过。

## 基准和回滚检查点

- [x] 当前分支 `codex/fly-2-sync`。本轮保留完整业务基准 `3bd8fc1`，含既有家庭财务/schema21/build68源码；网站与独立书稿未夹带。
- [x] 数据库连接适配检查点 `103c389`，原客户/任务/订单/家庭财务/同步相关 35 项通过。
- [x] 受控业务接口检查点 `93c75ec`；命令/版本/幂等/旧 schema 测试 4 项，连同家庭财务 11 项通过。
- [x] 实际用户 DB 在任何生产迁移前用 SQLite Backup API 备份到忽略的 `artifacts/private/p0-stage01-baseline-20261124`，schema21、integrity_check 通过。本轮测试只使用内存/专用临时目录，未把真实用户 DB 升级。
- [ ] 后续存储/服务/桌面/文档检查点及最终 hash，收尾后补充。

## 实际功能与主要文件

- [x] 原仓储和生成代码保留，分离 Flutter 默认连接与 native 显式连接；`lib/core/database/database_connection*`。
- [x] `lib/core/local_service/business_service.dart` / `model_codec.dart`：客户任务受控校验、UUID、事务、expectedVersion、幂等回执、原 outbox。
- [x] `lib/core/storage`：集中路径、容量/权限、原生快照、升级前备份、迁移摘要验证和源保留。
- [x] `lib/shared/backup`：数据库/完整备份、清单、防危险归档、真实恢复、失败回滚保留、按时间/数量/占用清理与对象引用回收。
- [x] `bin/fly_service.dart`、`local_business_server.dart`：独立 Dart AOT、loopback、OS 凭据、根目录锁、受控 API、变更通知。
- [x] `service_client.dart`、`desktop_repositories.dart`、`main.dart`：后台发现/启动、原生桌面单 executor 兼容通道，客户任务主操作接入。
- [x] 后台服务设置、连接断开提示、存储占用、备份入口、保留设置和备份文件管理代码已加入。
- [ ] 完整桌面 UI 联调、全量回归、最终静态检查/Windows 构建尚待完成。

## 选型与数据变化

继续 Flutter/Riverpod/GoRouter、Dart/Drift/SQLite。复用已有语言、领域、仓储、文件/备份和同步代码，没有引入 Python/Rust 本机服务、Redis 或完整同步引擎。新直接依赖均为已经锁定的传递依赖 sqlite3 3.5.2、ffi 2.2.0、stream_channel 2.1.4；无版本升级。

schema21→22 仅本机 `service_commands(command_id, request_hash, operation, result_json, created_at)` 与时间索引。回执与业务修改同事务，排除同步白名单。旧 ID、外键、软删除和业务字段保留。

## 启停、API、目录和恢复

操作说明：[服务](FLY_SERVICE.md)、[API](LOCAL_API.md)、[存储](DATA_STORAGE.md)、[备份恢复](BACKUP_AND_RESTORE.md)。桌面设置提供操作，Windows helper 与主程序一起携带。停止服务后不能继续提交业务，重新连接复用/恢复服务，不悄悄打开第二个写连接。

## 已运行测试与资源

- [x] 存储/既有备份与家庭财务联合 18 项通过。
- [x] 新完整/数据库恢复、失败回滚、恶意/篡改归档、保留对象清理、存储、安全 API 联合 11 项通过（后续新增改动仍需最终复验）。
- [x] Windows Credential Manager 合成密钥写/读/改/删；真实 HTTP 拒绝未认证/Origin、同根实例排他、桌面/业务并发写入、客户端关闭后重连通过。
- [x] 首次独立 AOT 实跑：冷启动 1375ms，working set 25,899,008 bytes，private 20,283,392 bytes；10.263 秒空闲样本单核 CPU 增量 0%；故障重连 2220ms；重复实例拒绝、已保存记录保留、正常停止清理发现文件均通过。数据量很小，不代表大库压力测试或长期资源上界。
- [ ] 最终完整客户端测试数、静态检查、Windows 构建、最终资源复验待补充。
- [ ] macOS 均未实测，不宣称通过。没有打包 Android 或开始 P1/AI。

## 风险与未验证项

原生桌面 Drift 兼容通道仍有高权限，不能用于浏览器/AI。旧领域尚未全部迁入业务命令，但已共享服务单一 executor，需继续分领域收口。列表基础 API 目前复用原列表查询后切页，尚未完成大库分页性能优化。

维护会暂时暂停工作区。更高 schema、不可读数据库、其他窗口连接或空间不足应失败安全。升级/恢复的安全快照和最新备份可能超过保留空间目标。凭据保护不等于抵御同 OS 用户的恶意软件或调试器；主库和业务备份仍是用户本机文件。

Windows 登录项真实注销/登录、系统强退/断电、超大数据、跨卷故障、真实 macOS 凭据/签名/Sandbox/启动项仍需分项验收。没有测试的平台保持待办，不用模拟结果冒充。

## 下一阶段复用与停止边界

未来 AI 可复用受控客户/任务读取与命令契约、事件、OS 凭据接口、路径与备份维护边界；不得获取 desktop SQL 能力或直接执行 SQL。此次不接 Provider，不创建 AI 空接口/模型表，不开发 Chrome、手机、Drive、语音、翻译、支付或会员。完成本阶段后停止。
