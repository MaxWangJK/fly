# 完成反馈与任务详情修复（2026-12-07）

## 范围与基准

- [x] 基准 `6be1a5f` / `dashboard-color-verified-20261207`；只调整表现层，保留首页颜色、业务规则、Schema26、Service1.8.1及正式签名身份。
- [x] 客户跟进、任务列表、四象限和日历在保存前捕获实际控件中心的全局坐标，成功后转换到根Overlay坐标显示短暂反馈，不再固定于右上方。
- [x] 任务反馈在异步保存前捕获Overlay及主题，不依赖保存后仍存在的任务行；支持减少动画，950ms清理、重复反馈替换且不拦截鼠标。
- [x] 移除任务完成和客户跟进成功的底部Snackbar；保存失败信息保留，未修改删除的撤销反馈。
- [x] 任务列表按当前有效投影协调选择；任务完成/取消完成/筛选后不在当前列表则清空选择，不显示旧详情。加载及错误期间不误清空选择。
- [x] 隐藏复盘主页AI日/周/月分析入口，基础/引导复盘和历史卡片保留。

## 文件

- `lib/shared/design_system/success_feedback.dart`：异步安全反馈捕获、坐标换算。
- `lib/features/tasks/presentation/widgets/task_components.dart`、`task_completion_feedback.dart`：实际复选框锚点、只在保存成功后反馈。
- `lib/features/tasks/presentation/task_list_page.dart`、`lib/features/matrix/presentation/matrix_page.dart`：接入位置、列表选择协调。
- `lib/features/calendar/presentation/calendar_page.dart`、`mobile_calendar_workspace.dart`：桌面/手机日历内任务完成锚点。
- `lib/features/customers/presentation/customer_list_page.dart`、`customer_extension_panel.dart`：客户跟进锚点与成功提示精简。
- `lib/features/reviews/presentation/review_home_page.dart`：隐藏入口。
- `test/completion_feedback_20261207_test.dart`：异步触发控件卸载、明暗动画策略、真实SQLite列表选择及底部提示断言。

## 验证

- [x] 最终全项目analyze零问题。
- [x] 主要相关回归最终一轮32项全通过（新增4项行为回归）；前期编译与夹具清理/模拟平台还原问题已修正，未隐瞒为首次全绿。
- [x] Flutter实际渲染4组通过，生成10张隔离截图，检查桌面/手机客户页面；位置另外由完成反馈坐标断言核验，合成界面不冒充真机。
- [x] 补充日历及反馈回归8项全通过（含重复验证的4项反馈测试），总共36个不同相关用例闭环；最终analyze零问题。
- [x] Windows Release构建131.8秒，Inno安装包编译27.906秒；456文件完整载荷，Service/Host/扩展与已验证基准逐文件一致。
- [x] APK发布构建221.8秒；包名com.flyproduct.fly、版本2.0.37+73、原证书SHA256匹配，最终APK CRC及三种架构的libapp.so无调试段检查通过。编译中间ELF曾提示DWARF，最终AGP产物已实际确认剥离。
- [x] 安装器编译日志逐一包含456个载荷条目，全部SHA256再核验；10个变更源码SHA256与验证时一致，最终桌面/APK产物晚于源码。
- [ ] 干净Windows10安装、Android手机、Apple真机、其他DPI及多屏实机未验。

测试仅使用隔离内存数据库/演示数据，不修改生产库、后台注册、浏览器Profile或官网/书稿/扩展既有调整；模型调用0。本轮不执行安装或推送。

## 回滚

代码可回到基准 `6be1a5f`，无数据库迁移。保留原安装包与数据目录；先保存草稿并退出桌面程序再手动更换完整安装。安装包内配套Service1.8.1，不能单独复制桌面EXE丢弃依赖。

## 最终交付

- [x] 生产修复提交 `4849740`；本地验证标签 `completion-feedback-verified-20261207`。不推送。
- [x] Windows10 x64安装包 `dist/Fly-Setup-2.0.37-build73-20261207-feedback.exe`（22,302,319字节）。安装器没有代码签名，未自动执行安装。
- [x] Android原签名包 `dist/Fly-Android-2.0.37-build73-20261207-feedback.apk`（137,888,807字节）。
- [x] 完整载荷/签名/包名/哈希证据：`docs/verification/completion_feedback_20261207_builds.json`、`completion_feedback_20261207_payload.json`、`completion_feedback_20261207_apk.json`、`completion_feedback_20261207_tests.json`。
- [x] Windows为安装EXE，没有生成ZIP交付；旧安装包保留。
- [ ] 干净Win10安装与Android真机手感、其他DPI及Apple平台仍由后续实际设备验收，构建不等于这些场景已经通过。
