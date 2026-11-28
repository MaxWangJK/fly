# 共享组件

| 职责 | 真实实现 |
|---|---|
| 原生按钮、输入框、菜单、弹窗 | FlyTheme统一所有Material状态，不重复包装每个控件 |
| 与模型同步的编辑 | ModelTextField及ModelTextEditing，保留焦点/IME |
| 页面标题 | FlyPageHeader，窄栏Wrap与可访问性标题 |
| 状态 | FlyStatusChip，语义色+文字/图标 |
| 金额 | FlyMoneyText，接收原格式字符串，不定义计算公式 |
| 错误/重试 | FlyErrorState，liveRegion与可选真实重试 |
| 列表列头/列对齐 | WorkspaceListHeader/Columns |
| 无数据 | WorkspaceEmptyState；筛选空结果保留查询条件 |
| 优先级 | PrioritySelector，现有枚举和回调，英文显示映射 |
| 移动新增/搜索 | 原MobileWorkspaceActions，原业务保存入口 |

- [ ] 组件Gallery和交互状态验收随UI-M2更新。
