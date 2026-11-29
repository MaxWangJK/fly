# Jade & Ink · Mobile

- [x] 客户/订单使用FlyMobileRecordRow，手机不再渲染WorkspaceListHeader/WorkspaceListColumns；客户头像38、名称16/600，副标题和状态/日期分层，自适应文本高度。
- [x] 订单左侧订单号/客户/日期，右侧状态及原订单销售金额；不新算法换汇。任务名称优先、所属清单为副标题，日期/优先级保持辅助层级。
- [x] MobileWorkspaceActions用ScrollNotification + 局部ValueListenableBuilder，标题92收至52（只重建标题，不重建业务列表），搜索移到顶部。新增保留单个FAB；旧桌面搜索框不改为手机FAB。
- [x] 客户筛选继续真实更新原provider/路由；横向分类可滚动，更多筛选为多段Sheet，清空不改变其他业务对象。
- [x] 五入口胶囊保留客户/订单/任务/文件/我的；深石墨、玉石滑动选中、48以上触控区，安全区外边距；大字增高到76，标签可省略且Tooltip/Semantics保留全名。
- [x] 键盘打开隐藏底部胶囊与新增FAB，列表保留底部可达空间；文件原顶部搜索与动态列数继续保留。
- [x] 最终48组矩阵4分52秒通过（含320/360/390/430/844横屏、英文150%、模拟DPR和减少动态效果）；真实Sheet手柄/键盘、名称校验及队列专项11项17秒通过。原生设备另列。
- [ ] Android真机/TalkBack、iOS真机/VoiceOver未验证；WindowsWidget模拟不能代替原生验收。

- [x] 首次NestedScrollView方案在滚动后遮挡外置筛选栏，交互测试发现后移除；单一原列表继续持有滚动控制器，顶部标题局部收缩，筛选不进入重叠绘制区。后续回归结果见阶段报告。
