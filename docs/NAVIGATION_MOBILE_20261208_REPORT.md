# 2026-12-08 导航拖动、客户当天列表与手机基础版

## 范围与基准

- 基准：`3f1ab199642497686da8230400a64c9352c60222`，当前工作分支 `codex/fly-2-sync`。
- 可恢复源码快照：`build/navigation-mobile-20261208/baseline-source.zip`。
- 目标 Desktop / Android：`2.0.40+76`；Service `1.10.0`、Schema `28`、Extension `0.7.0` 不变。
- 本轮不操作 `E:/workSpace/fly2.1` 正式数据，不执行安装、推送、部署、真实浏览器或模型请求。

## 实际实现

- [x] 桌面今日工作台、客户、订单、任务、日历、四象限、文件及启用的附加模块可拖动排序，保留原功能入口与选中路由。
- [x] 客户级别、创建客户中的级别/状态/来源，订单状态导航，任务清单/视图/标签，文件筛选中的自有标签支持拖动；手机使用长按，不拦截普通单击。
- [x] 客户级别原有上移/下移菜单与拖动使用相同显示顺序，避免互相覆盖。
- [x] 本机 `navigationOrder.v1` 偏好保存顺序；隐藏项保留原槽位，新增项追加。仅影响界面顺序，不修改业务 ID、父子关系或标签关联，也不加入设备同步白名单。
- [x] 拖动采用分组私有载荷与落点边框反馈，拒绝不同分组及文件拖拽；连续保存串行，失败保留原顺序并提示。
- [x] 当天客户列表已观察到的到期客户改成未来日期后仍保留到当地当日结束；关闭重开后仍保留，次日重新计算。只保存当日 ID，不伪造已跟进记录、客户状态或新的客户资料。删除客户仍从列表移除，显式搜索/筛选仍生效。
- [x] 当日成员保存在本机 `customerTodayMembership.v1`，并发过滤视图以事务合并；原客户表、跟进关系与服务查询契约不变。
- [x] 手机/平板不创建 AI 客户端、无客户分析与记忆入口、无 AI 设置入口；旧桌面工作台、工具和资料库偏好不再让移动设备进入桌面模块。
- [x] 客户、订单、任务、文件、我的与电脑连接同步保留，现有任务内日历/四象限/复盘功能未删数据；桌面 AI 能力不受影响。
- [x] MacBook 源码与数据分离、必需文件、私有配置、固定 SDK、macOS helper 及 iOS 构建文档：`MACBOOK_TRANSFER_AND_BUILD.md`。

## 主要文件

- 新增：`lib/app/settings/navigation_order.dart`、`lib/shared/design_system/reorderable_navigation.dart`、`lib/features/customers/presentation/customer_today_membership.dart`。
- 导航与移动入口：`lib/app/app.dart`、`lib/app/settings/navigation_settings.dart`、`settings_center.dart`、`lib/app/shell/app_shell.dart`、`primary_navigation_rail.dart`、`my_page.dart`。
- 客户：`customer_providers.dart`、`customer_sidebar.dart`、`customer_list_page.dart`、`customer_create_dialog.dart`、`customer_status_choices.dart`、`customer_detail_panel.dart`。
- 订单：`order_sidebar.dart`、`order_list_page.dart`。任务：`task_sidebar.dart`、`task_detail_panel.dart`、`widgets/task_view_links.dart`。
- 其他：`files_workspace.dart`、`ai_client.dart`、`pubspec.yaml`。
- 新回归：`test/navigation_today_mobile_20261208_test.dart`；原移动工作台用例按此次手机基础版需求更新为“不显示桌面工作台”。
- 新构建与验证：`scripts/build_navigation_mobile_20261208.ps1`、`verify_navigation_mobile_20261208.ps1` 及对应 `tool/package_navigation_mobile_20261208.py`、`verify_navigation_mobile_20261208.py`。

## 测试证据

- [x] 26 项相关回归一次通过：新增导航/当天列表/手机、既有客户订单导航、状态、文件路径及移动交互。日志 `build/navigation-mobile-20261208/regression-final.log`。
- [x] 最后任务标签、客户菜单与拖影微调后，10 项导航/客户用例重新通过：`test-delivery.log`；额外 3 项任务保存、千任务惰性构建/日历与四象限回归通过：`task-regression.log`。共 29 个不同相关用例闭环，不是一次全仓 29 项运行。
- [x] 最终 `flutter analyze --no-pub` 无问题：`analyze-delivery.log`；已格式化修改文件。
- [x] 真实 Flutter 隔离截图检查：390×844 手机、1000×800 平板，以及客户/订单详情与列表。测试资料均为虚构；不是 Android/iOS 真机。
- [x] 实际指针拖动验证顺序变化，普通单击仍立即响应；重开、隐藏再显示、新项目、无效源 ID 测试。
- [x] 改期后保留、重开、次日过期、删除生效、未来客户不误加入；真实 Repository 保存后 UI Provider 保留且不写跟进历史。
- 早期失败为测试库未初始化、测试异步清理、截图等待及旧手机工作台入口断言；已修正并复验。一次并行构建与测试争用原生 DLL 导致构建失败，改为顺序执行。保留早期日志，不将其描述为一次全绿。
- 窄表格原有横向滚动测试产生一次“拖动中心点位于视口外”的非致命提示；最终断言通过，未以此声称所有窄屏交互已全面验收。

## 工件与安装

- [x] Windows Release 主程序构建成功，嵌入 `2.0.40+76`。
- [x] 配套 Service 重建，Windows 安装 EXE 最终编译 54.281 秒，454 个载荷文件的清单/编译条目/哈希及源码指纹核对通过。实际使用 `Windows-Installer-Source-final`，旧中间载荷保留不删除。
- [x] Android 包名 `com.flyproduct.fly`、版本 `2.0.40`、versionCode `76`，原签名 SHA-256 身份核对通过；APK CRC 及 arm64-v8a/armeabi-v7a/x86_64 三份 libapp.so 最终均无 debug sections。
- [x] 发布给用户测试的 APK 为 Release、原签名、Dart 混淆；本次构建临时关闭 Java/R8 与资源压缩，因此比先完成的标准压缩包大约 6.7MB。实验开关已从持久源码撤回，正常构建仍采用原压缩默认值；不声称该测试 APK 与默认命令逐字节可重现。真实构建模式与 APK 哈希绑定记录在 `artifact-build-notes.json`。
- [x] 本机约 8GB 内存，原 Gradle 配置为 8GB 堆/4GB Metaspace，导致内存紧张。已将构建上限设为 2GB 堆/768MB Metaspace、单 worker、关闭并行；不改变 Fly 的运行时内存或后台逻辑。保留初始失败及成功标准包/测试包日志，不把中间构建警告当最终失败。
- [x] 安装载荷中的真实 AOT Service 在临时库实测：1.10.0/Schema28，冷启动 2142ms、工作集约 27.9MiB、私有内存约 23.8MiB，10.393秒空闲采样单核 CPU 为 0.0%。单实例、客户端关闭后复用、异常退出恢复、数据/本机画像持久化与停止清理均通过。此为隔离样本，不是所有电脑的性能保证。
- [x] 所有最终工件及大小/哈希见 `build/navigation-mobile-20261208/final-artifact-verification.json`；后台结果见 `native-service.json`。Windows 安装包未声明 Authenticode 商业签名。
- 不交付只含单个 `fly.exe` 的不完整目录；Windows 使用完整安装 EXE，保留原 AppId 与用户路径。Native Host 与插件使用上一轮核验组件，Service 重新构建。
- 安装前先保存编辑并在设置停止旧后台，关闭桌面；保留完整业务备份。不自动执行安装，不覆盖用户正式库。

## 未验证与限制

- [ ] 干净 Windows 10 安装、Android 实机、Apple 平台构建/签名/沙盒/后台服务和真实手机电脑同步验收。
- [ ] 真实鼠标/触控硬件、多屏 DPI 和屏幕阅读器完整验收。
- 导航顺序为本机偏好，不重新定义云同步或跨设备业务排序。任务标签拖动不改变任务或清单归属。
- 当天客户保留的语义是“当天已进入本列表的客户”，不是把全部未来客户纳入今天；第二天按真实跟进时间重新计算。
- 本轮未实现新的 AI、Chrome 阶段、账号、支付或 Apple 原生后台重构。

## 回滚

Schema 无变化。保存编辑、停止相关进程后，可使用之前完整程序版本与正常备份恢复路径回退；不要用早期不兼容 Schema28 的程序打开现库。源码回滚仅恢复本轮文件，不覆盖官网、书稿、原扩展删除等既有改动。两个新增本机偏好不会改变业务表，旧程序可忽略；不要为回退删除整个数据库或数据目录。

MacBook 必需文件、业务目录和签名注意事项另见 `MACBOOK_TRANSFER_AND_BUILD.md`。当前源码路径不是业务数据根，复制源码不等于迁移客户与附件。


## 交付文件

- `dist/Fly-Setup-2.0.40-build76-20261208.exe`：22,367,587 字节，SHA-256 `75b2b355f175f57f688bd454ad7bcd1f45b91d96c7d243af1cce512fd9405fac`。
- `dist/Fly-Android-2.0.40-build76-20261208.apk`：144,108,370 字节，SHA-256 `2a5a0ceb9758e65313b5d36e8fb7f0d3363398d76620f929f7dd59e984af0b16`。
- 两个工件都有相邻 `.sha256.txt`；Windows 为安装 EXE，不是 ZIP。
- 本轮源码更改快照和对应差异位于 `build/navigation-mobile-20261208/verified-source-changes.zip` 与 `verified-source-changes.patch`。用户追加授权保存本地 Git 提交；未推送、安装或部署。Mac 复制时须包含当前本地提交，不要只依赖远端仓库。
