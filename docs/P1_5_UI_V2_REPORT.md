# Fly UI 2.0 — Jade & Ink 实施报告

当前：可用环境实施及测试包交付完成（2026-11-29）；平台限制保留。版本2.0.33+69；基准8910e2f / `ui2-jade-ink-baseline-20261129`，首个布局检查点bd786e0，功能源码检查点386528e，最终打包源码8667c17。最终工件和验收记录补齐后再更新此状态。

## 实际实现

- [x] M0：读取完整1513行需求、既有AGENTS/交接/架构/任务文档。用户补齐五段视频后OpenCV各抽10帧、逐张检查联系表，共50帧。不是观看每个视频帧；视频和抽帧未进入应用素材或Git。补充解读第八节重复Prompt按用户指令忽略。出处见[设计方向](ui/UI_V2_DESIGN_DIRECTION.md)和[视频证据](verification/ui2_reference_videos.json)。
- [x] M1：移除380默认/560上限造成的局部列表挤压，按模块55/45比例、分类优先收起、可调分隔线/双击复位。详情关闭/全宽/恢复后原控制器、列表搜索和未保存文字保留；局部GlobalKey不进入维护界面。不同模块重置模式。
- [x] M2：复用唯一ThemeExtension，暖白/石墨/墨绿/玉石/琥珀及独立深色主题，保留七个旧palette ID。系统字体、金额tabularFigures；无新增UI依赖。陶土色初稿对比4.4825未通过，修为4.6011，不放宽4.5标准。
- [x] M3：真实应收按币种、原预计利润、跟进/今日/逾期/重要紧急等工作台。每组预览最多3项，数量与完整队列同源；惰性列表/搜索/真实记录详情。桌面Rect起点到右侧抽屉；手机45/72/95%真拖动Sheet，根导航遮罩、键盘展开和恢复。无假图表/收费调用。
- [x] M4：客户名称先阅读、显式编辑，重复名称/空值/失败保留原校验与草稿，低频属性折叠。订单原财务三列/两列/一列自适应，原计算不变。任务快捷日期、保存成功后补位/真实撤销；日历、矩阵、文件沿用原数据与交互，继承新主题和轻量拖动反馈。
- [x] M5：独立手机客户/订单双层行，任务名称优先；局部吸顶标题、搜索、单一新增FAB。横屏约束筛选区域，五入口深石墨胶囊/玉石滑移选中，键盘避让。My工作台入口尊重原工作台可见偏好，不强开隐藏模块。
- [x] M6：统一100/170/200/240/290ms令牌、Reduce Motion、真实停靠手柄与辅助高度操作。动画无业务写入；不可见列表不积压移除Ticker。原拖动阈值/实际移动及失败处理保留。
- [x] M7：实际截图、Golden、回归闭环、隐藏原生Profile、独立Service和新Windows/Android测试工件已完成；未验证平台另列。

## 主要文件及边界

- 壳层：`lib/app/shell/{app_shell,primary_navigation_rail,my_page}.dart`。
- 共享：`lib/shared/design_system/{adaptive_workspace,resizable_pane,adaptive_filter_panel,detent_sheet,animated_records,capsule_navigation,mobile_record_row,mobile_workspace_actions,fly_color_scheme,design_tokens}.dart`。
- 页面：Dashboard及客户/订单/任务/文件presentation；同步仅紧凑按钮文本布局，不改连接机制。
- 偏好：原`appSettings` JSON `ui.calm.workspace.v1`新增按模块ratio；旧widths字段兼容保留。无schema迁移、无业务ID替换；schema25、Service1.3.0与原AI/权限/同步/财务规则保持。
- 测试：新增自适应/工作台/手机交互/Golden及真实App截图和尺寸工具。只使用合成隔离库，不打开或改写生产库。PNG缩略图真实解码；PDF仅元数据图标，不据此宣称内置PDF阅读。
- 打包核对：`scripts/verify_ui2_release.ps1`按当前源时间/版本/完整Service清单/ZIP逐项哈希/原Android证书核对，不执行安装覆盖用户数据。
- 官网`web/src/site.php`和独立书稿保持用户原工作，不夹带提交。未调用任何收费AI（0次），不推送/部署/发布，不进入新AI或Chrome阶段。

## 已知修复过程

中间失败日志保留，不能把旧失败运行改写成通过：手机NestedScrollView吸顶遮住筛选后改为局部ValueNotifier；英文大字同步按钮溢出后增加约束；横屏任务筛选挤占列表后限制其可滚高度；行动Sheet改用根Navigator遮住导航；测试缩略图异步未解码则预热真实fixture图片；全宽Stack无非定位尺寸导致详情不可操作后改用expand，并增加控制器身份及真实App全宽/关闭/恢复断言。旧回归的重复文本定位与月格拖动离屏目标改为稳定键及先滚入可见范围，保留原保存/撤销断言。

## 验证证据（持续更新）

- [x] 最终analyze零问题21.8秒；固定Flutter3.47.7/Dart3.13.5。
- [x] 编辑/实际导航/输入连续性/独立Golden比较合计17项55秒通过。不是只更新Golden基线后宣称对比通过。
- [x] 工作台0/1/7/30/100/500等边界、惰性列表和真实手机停靠/键盘/名称校验11项17秒通过；早期样板、专项和修复记录保留在.buildlog，不替代最终全量结果。
- [x] 最终48组尺寸矩阵通过（4分52秒）：7桌面尺寸+5手机/横屏尺寸，各四种语言/文字/明暗组合，DPR1/1.25/1.5/2/3为模拟。
- [x] 164张最终实际App截图（正常/英文150%、桌面/手机、浅/深），外加8张初期样板；最终手机圆角修正后分别2项51秒/2项59秒重捕获，已检查。四个受控Golden独立比较通过；不是将整App截图冒充Golden。详情见[视觉证据](verification/ui2_visual_validation.json)和[逐页自评](ui/UI_V2_VISUAL_AUDIT.md)。
- [x] 首轮全量：816通过 / 13失败 / 3跳过，18分39秒。13项失败中12项来自旧版位置/折叠/文案断言（含三个手机尺寸），1项是测试指向旧阶段helper；未发现这些失败要求修改业务规则。随后相关11文件重跑39通过/2失败（2分27秒），两项展开后滚动布局同步补齐，再独立2项/9秒通过。13个失败用例均已在复验范围内，覆盖首轮829个不同用例；**没有一次修后全量全绿运行的声明**。3个跳过依赖独立同步后端环境，不代表已部署验证。逐项闭环见[测试证据](verification/ui2_test_results.json)。
- [x] 最终analyze零问题38.7秒；补齐弹层裁切后手机真实手柄/键盘/名称失败与独立Golden合计8项22秒通过。其余最后变化仅为旧测试路径/定位和配套helper修正。
- [x] 隐藏原生Profile、Service冒烟与Windows/Android工件核验通过，见下方实际结果。

## 平台与性能限制

- [ ] Android真机安装/触控/TalkBack、macOS/iOS、系统DPI/读屏、干净Windows10安装和签名分发未验证。Widget逻辑尺寸/模拟DPR不是原生设备验收。
- [x] Windows原生隐藏Profile已经实测，仅表示以下合成数据结果；不冒充前台60FPS或真实启动耗时，无Service传输和实际视频解码负载。
- [ ] 颜色、层级和审美评分是视觉评审，不能代替客户真实使用反馈或设备验收。

## 更新与回滚

更新前保存工作并在设置停止旧后台；安装器或便携完整目录均包含Service及原生库，不能只替换fly.exe。卸载/升级不删除生产数据，本轮未更改schema。回滚先完整备份并停服务，在隔离副本验证后使用基准标签对应的完整旧包；不删库、不用代码回滚代替数据库恢复，也不重置官网/书稿。最终标签和工件哈希见验收证据。

下一步等待用户实测反馈；本轮结束后停止，不自动进入新模块。

## 新增依赖与许可

- [x] `pubspec.lock`和第三方依赖未改变；没有新增Flutter/native库、字体、模型或动画框架。固定SDK构建，沿用现有原生组件及LICENSE/NOTICE流程。
- [x] 用户参考视频/联系表只用于观察，未打入应用/源码素材；生成PNG测试图片为本地合成样例。系统字体只由测试加载，不作为安装包字体分发。

## 实际 Windows Profile 与 Service

- [x] 在隔离源码副本构建并运行真实Windows Profile，当前宿主"Windows 10 Pro" 10.0 (Build 19045)，4逻辑CPU；隐藏窗口、逻辑1424×861、DPR1.0。1000客户/1000任务/1000文件索引，原UI/仓储+内存库；无Service传输、真实视频负载或收费AI。
- [x] 夹具数据准备22883ms，准备完成后首次UI栅格293ms；不能当生产冷启动。RSS 305.9MiB、峰值328.3MiB，10854ms空闲采样单核CPU 0.00%。281帧，build P50/P95 3.907/54.356ms，raster P50/P95 18.282/36.091ms，框架错误0。
- [x] 同方法旧P1.5基准f217da5：首次UI311ms、RSS304.6MiB/峰值326.3MiB、空闲单核2.37%、build P95 73.752ms/raster P95 37.509ms。机器负载和采样帧不同，只提供绝对测量，不宣称普遍提速或60FPS；新导航/主题和有限队列的前台触控仍需设备验证。逐路由数据见[Profile](verification/ui2_ui_profile.json)。
- [x] 完整Service独立隔离冒烟：1921ms冷启，RSS 26.3MiB，空闲单核CPU 0.00%，异常恢复2234ms；重复实例拒绝、关客户端后复用、崩溃后任务/已锁记忆保留、停止清理发现文件均通过。PE子系统2不弹控制台；schema25/Service1.3.0。见[服务实测](verification/ui2_service_smoke.json)。

## 新测试包与完整性

- [x] 打包源码`8667c17`，版本2.0.33+69。固定SDK Release，Windows和Android构建成功；没有为消除上游版本提示升级依赖。
- [x] Windows安装器：`dist/Fly-UI2-Jade-Ink-Setup-2.0.33-build69.exe`（21608335字节）；完整ZIP：`build/windows/Fly-UI2-Jade-Ink-Windows-x64.zip`，229个文件逐项长度/哈希核对，含175个Service配套文件。不能只复制主exe。安装器已生成，未执行覆盖用户安装，未做Windows分发代码签名。
- [x] APK：`dist/Fly-UI2-Jade-Ink-Android-2.0.33-build69.apk`（137659651字节），包名com.flyproduct.fly、versionName=2.0.33 / versionCode=69；原证书SHA256一致，签名和复制后哈希均验证。未换签名，未在Android真机安装。
- [x] 安装器、APK、ZIP、app.so及Service的SHA256在[工件证据](verification/ui2_builds.json)；源码时间检查防止将旧产物当此次交付。
- [ ] 干净Win10安装、前台Release真实业务/视频负载、Android真机、macOS/iOS、OS DPI/读屏和签名分发仍未验。用户测试包不是上述平台全部验收完成的证明。

本轮最终本地标签`ui2-jade-ink-verified-20261129`。源码与文档检查点均留在本机，不推送；阶段结束，等待用户测试，不进入新AI/Chrome开发。

## 构建提示与后续限制

- [x] Windows Release 218.0秒，Android Release 894.1秒；原生Profile隔离副本511.8秒编译。构建耗时与软件启动/运行耗时不同。
- [ ] 上游插件Built-in Kotlin迁移、SDK XML版本和生成ELF的DWARF提醒仍存在；固定工具链本次构建成功，不代表未来SDK兼容或外部商店分发审查完成。未为消除提醒无关升级依赖。
- [ ] 英文150%下部分二级标题/Importance会换行，Connect/Customers部分场景省略但保留语义/Tooltip，见视觉审查。后续真机反馈后再微调，不以静态评分掩盖限制。
