# Fly P1.5 UI 审查（2026-11-28）

- [x] 基准86f8c61 / p1-5-ui-baseline-20261128，原官网和独立书稿修改保留。
- [x] Flutter3.47.7/Dart3.13.5、Riverpod、GoRouter、Drift，schema25；正式Service1.3.0。UI改造不修改核心接口。
- [x] 复用shared/design_system下ThemeData、FlyColorScheme、ModelTextField、列头、目录、优先级、空状态；不创建第二套ui主题目录。
- [x] 七套旧调色板，默认大面积米色，正文13、轨道52、二级236、列表488；1000宽常转单栏，右侧辅助栏固定400/420。主题切换已有本地存储。
- [x] 既有五项手机导航为客户/订单/任务/文件/我的；日历、四象限在任务内可访问；保留路由及隐藏偏好，不恢复旧云登录入口。
- [x] Material Icons；Windows字体优先且其他平台回退不足，无运行时字体下载。需要系统字体回退、数字tabular和正文14。
- [x] 现有本地搜索带防抖/异步序号保护、分类结果及键盘；Ctrl+K仅非手机，需要Cmd和可发现的命令。重用原新建表单。
- [x] 原列表/详情采用稳定ID，客户选择已有末帧对齐；现有输入连续性/切换/媒体/备份/同步回归不移除。
- [x] Dashboard重复数量柱状图需去掉；保留真实统计口径及分币种数据，改为原始记录可跳转行动队列。
- [ ] Windows DPI实际系统缩放、Profile帧时延/1000对象、Mac/iOS真机尚未实测，不用widget尺寸替代。

## 路由与页面映射

保留全部路径，仅更换表现：

- `/startup`
- `/me`
- `/files`
- `/notes`
- `/knowledge`
- `/knowledge`
- `/notes`
- `/dashboard`
- `/customers/today`
- `/customers/next7days`
- `/customers/inbox`
- `/customers/all`
- `/customers/deleted`
- `/customers/category/:id`
- `/orders/all`
- `/orders/important`
- `/orders/urgent`
- `/orders/outstanding`
- `/orders/normal`
- `/orders/deleted`
- `/orders/tag/:id`
- `/tasks/all`
- `/tasks/today`
- `/tasks/review`
- `/tasks/finance`
- `/tasks/focus`
- `/tasks/inbox`
- `/tasks/next7days`
- `/tasks/completed`
- `/tasks/trash`
- `/tasks/list/:id`
- `/calendar`
- `/matrix`
- `/tools/container-loading`
- `/`
- `/today`
- `/upcoming`
- `/inbox`
- `/completed`
- `/trash`
- `/list/:id`
- `/task/:id`

## 硬编码审查

计数仅用于定位；业务分类/素材颜色不应机械替换。

| 文件 | Color字面量 | 显式字号 |
|---|---:|---:|
| `lib/app/settings/settings_center.dart` | 0 | 3 |
| `lib/app/shell/primary_navigation_rail.dart` | 1 | 0 |
| `lib/features/ai/presentation/ai_assistant.dart` | 0 | 1 |
| `lib/features/ai/presentation/ai_settings.dart` | 0 | 1 |
| `lib/features/calendar/presentation/mobile_calendar_workspace.dart` | 0 | 4 |
| `lib/features/customers/presentation/customer_detail_panel.dart` | 0 | 18 |
| `lib/features/customers/presentation/customer_extension_panel.dart` | 4 | 2 |
| `lib/features/customers/presentation/customer_list_page.dart` | 5 | 5 |
| `lib/features/dashboard/presentation/dashboard_focus_board.dart` | 0 | 1 |
| `lib/features/dashboard/presentation/dashboard_page.dart` | 0 | 1 |
| `lib/features/family_finance/presentation/family_finance_page.dart` | 0 | 6 |
| `lib/features/files/presentation/file_entry_content.dart` | 0 | 3 |
| `lib/features/files/presentation/file_grid_visuals.dart` | 0 | 1 |
| `lib/features/files/presentation/files_workspace.dart` | 0 | 1 |
| `lib/features/knowledge/presentation/knowledge_article_view.dart` | 0 | 3 |
| `lib/features/knowledge/presentation/knowledge_developer_dialog.dart` | 0 | 1 |
| `lib/features/knowledge/presentation/knowledge_sop_map.dart` | 0 | 1 |
| `lib/features/notes/presentation/note_block_editor.dart` | 0 | 4 |
| `lib/features/orders/presentation/order_detail_panel.dart` | 0 | 41 |
| `lib/features/orders/presentation/order_list_page.dart` | 0 | 5 |
| `lib/features/tasks/presentation/task_detail_panel.dart` | 0 | 1 |
| `lib/features/tasks/presentation/widgets/task_components.dart` | 0 | 2 |
| `lib/features/tools/container_loading/presentation/scene/container_scene_view.dart` | 22 | 2 |
| `lib/features/tools/container_loading/presentation/scene/section_placement_editor.dart` | 0 | 1 |
| `lib/features/tools/container_loading/presentation/workspace/container_loading_page.dart` | 11 | 41 |
| `lib/features/tools/presentation/tools_sidebar.dart` | 0 | 1 |
