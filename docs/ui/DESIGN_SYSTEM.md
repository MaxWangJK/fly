# Fly Jade & Ink / Calm 兼容体系

- [x] 在`lib/shared/design_system`原有体系演进，ThemeData + FlyColorScheme ThemeExtension为唯一主题来源，Material Icons继续使用。
- [x] 默认暖白/墨绿/玉石方向（UI2）；保留原Calm组件契约；保留旧palette ID和用户已选偏好。颜色不是业务状态本身，标签和图标共同说明。
- [x] 系统无衬线字体，Segoe UI / SF Pro Text / Microsoft YaHei UI / PingFang SC / Noto Sans SC / Roboto回退；不下载字体、不加入字体依赖或素材。
- [x] 正文14，标题26/700，组件16/600，次要13、元信息12；金额只呈现原业务格式并使用tabularFigures，不重算金额。
- [x] 原生按钮/输入框由Theme统一状态；原ModelTextField保持输入/IME/选区，不能用值作为Widget Key。
- [ ] 各业务模块、尺寸/语言/可访问性验收以任务和阶段报告为准，主题存在不等于所有页面完成。

共享组件按实际需要建设，不照目录清单制造空壳。开发Gallery不会加入用户导航。原AI来源、授权、费用及确认提示完整保留。

## UI 2.0 表现层

- [x] FlyColorScheme仍为唯一ThemeExtension。深色导航、玉石选择与墨绿/琥珀工作台建立层次；默认色更新，原七个palette ID和用户偏好兼容。
- [x] 局部动画使用FlyMotion；列表惰性构建，详情按需展开，静态数据不装饰成趋势。
- [x] 只改展示及UI偏好，无数据库、服务、AI、同步或财务规则变更。详见[设计方向](UI_V2_DESIGN_DIRECTION.md)、[布局](UI_V2_LAYOUT_SPEC.md)、[动效](UI_V2_MOTION_SPEC.md)。
- [ ] 原生设备、读屏及系统DPI以阶段报告中的实际验收为准。
