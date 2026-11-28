# P1.5 Fly Calm Workspace UI/UX 实施报告

开始日期2026-11-28；当前正在实施，未完成项目不标通过。基准86f8c61、本地标签p1-5-ui-baseline-20261128。M0/M1检查点8321619；原官网与独立书稿保留且不夹带。

## 里程碑与真实验证

- [x] UI-M0：真实源码/路由/主题/组件审查、before截图。原有浅深捕获各1项14/15秒通过；桌面16场景截图保留。补充工具首轮平台调试变量复原、订阅收尾不正确导致失败/中止，修复后真实M1捕获20秒通过，不屏蔽Ticker/Timer断言。
- [x] UI-M1：默认Calm浅深主题、语义令牌、正文14/平台字体/数字、共享标题状态错误、优先级翻译/窄屏大字滚动；15项专项与原输入/排序回归44秒通过，最终analyze零问题25.4秒，16个桌面场景真实渲染20秒通过。初轮英文150%优先级溢出实际修正；截图字体注册缺字修复并重渲染。
- [x] UI-M2：自适应壳层、可调栏宽/真实偏好保存、模块位置与选择保留、命令/快捷新建/搜索焦点/Gallery；最终14项专项与原搜索/选择清理回归71秒通过。初轮误用不存在搜索测试文件、Gallery主题动画取样过早已修正；新增“我的”往返测试暴露位置未记忆，已修复。最终analyze零问题26.4秒，16场景截图29秒通过；本地检查点保存。
- [x] UI-M3：今日行动队列替代重复分布图，来源/日期/逾期与真实详情联动；客户组合筛选、单项清除和零匹配，真实状态看板/失败不搬卡，联系复制与下一步快捷日期、折叠详细资料、Composer防重复及草稿保护。26项122秒通过，补充5项13秒通过；最终analyze零问题22.4秒；16场景真实截图28秒通过，人工查看工作台/客户。初轮PageStorage bool/滚动double冲突、额外日期订阅未收尾均修正；输入测试显式展开资料后保留原IME/光标/落库断言。
- [ ] UI-M4 Orders。
- [ ] UI-M5 Tasks/Calendar/Matrix/Review。
- [ ] UI-M6 Files/Mobile/Settings/已有AI表现。
- [ ] UI-M7 最终全量、平台构建、视觉、无障碍、性能及Windows成品。

## 设计、组件与响应式

设计系统/色表/组件/布局/交互分别见[设计](ui/DESIGN_SYSTEM.md)、[令牌](ui/DESIGN_TOKENS.md)、[组件](ui/COMPONENT_GUIDE.md)、[响应式](ui/RESPONSIVE_LAYOUT.md)、[交互](ui/INTERACTION_SPEC.md)、[无障碍](ui/ACCESSIBILITY.md)。实际保留Material Icons、七套palette ID及原隐藏偏好，没有新增字体/动画依赖。开发Gallery在tool/design_system_gallery.dart，不进入正式导航。

Before：[桌面客户](ui/screenshots/before/desktop-light/customer-detail.png)、[桌面工作台](ui/screenshots/before/desktop-light/dashboard.png)。M1示例：[客户](ui/screenshots/m1/desktop-light/customer-detail.png)。最终After另外记录，不用阶段中间图冒充最终成品。Before完整手机/深色16场景未捕获，只有原浅/深关键页面及当前桌面基线；后续After不能伪称完全一一对照。

## 业务、数据与安全保护

- [x] 数据库Schema仍25；客户/订单/任务模型、ID、财务公式、重复规则、同步协议、AI Provider/记忆/工作流/密钥及Service契约不改。
- [x] UI宽度/密度偏好仅复用appSettings，串行保存；独立本地UI状态不是第二套业务数据库。新任务调用原仓储，客户/订单复用原表单。
- [x] 不使用生产库进行测试，不自动调用AI，不发送业务资料到官网，不加入Chrome或新AI交互。
- [ ] 最终业务全量回归未完成，不能将专项/视觉通过当全部业务验收。

## 性能、平台及尚未验证

- [ ] 本轮Profile帧时延、1000对象、UI主进程/Service资源和改造前后对比待实际执行；第四/第五阶段数据只作历史，不冒充本轮Profile。
- [ ] Windows100/125/150%原生DPI与Flutter文本125/150%是不同检查，未做原生DPI不能标通过。
- [ ] Windows最终构建/原生独立后台与实际运行、Android构建尚未完成；Mac/iOS真机、签名、读屏未验证。
- [ ] 国际化全页面清点和实际窗口矩阵仍在后续里程碑。

## 回滚及边界

每模块保留本地提交。无Schema迁移，不删/回滚用户库；回滚先保存工作、完整备份、停止后台，恢复配套完整程序，在隔离副本验证。新UI本地设置可被旧版忽略；不以reset/clean清理原官网/书稿或用户数据。

明确业务延后项见[deferred](ui/DEFERRED_FEATURES.md)。本阶段完成后停止，不开发Chrome、AI新交互、Drive、同步或支付。未来Chrome仅可复用设计令牌、图标语义和交互规范，不继承desktop SQL/认证权限。
