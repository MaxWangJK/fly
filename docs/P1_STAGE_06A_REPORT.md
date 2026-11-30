# Fly Chrome Stage 6A 检查点

日期为 2026-11-30。上一轮交付由 [第六阶段初始报告](P1_STAGE_06_REPORT.md) 记录。当前扩展 0.1.1，Service 1.4.1，Native Messaging 协议 1，SQLite Schema 25。

| 项目 | 本轮实际实施 |
| --- | --- |
| Windows 连接 | Host 注册脚本增加 Check、文件检查、幂等写入和错误指引。Host 区分定位文件缺失、凭据缺失、后台停止和版本不兼容。 |
| Native Messaging | 响应按请求关联，独立超时，过期响应忽略，断线清理原 port 请求。集中校验操作、列表与绑定结构。 |
| Workspace | 20 条每页，按 Service 的 nextOffset 继续，跨过旧 100 条界限。刷新保留分域搜索；瞬时翻页失败保留上一页，撤销权限清空已有显示。 |
| WhatsApp Web | 临时 activeTab 授权、顶层聊天标题、抽屉内工作区、会话代次、用户主动的轻量入口和聊天文字预览。识别到名字不足以查绑定，需人工核对账号和联系人国际号码。 |
| 客户关联 | Service 原事务保存版本及幂等回执，明确的读写授权。支持搜索、绑定、换绑、解绑、客户软删除提示及基础档案。绑定复用命名空间 app_settings，无新迁移。 |
| 业务边界 | 聊天方向及时间标为未验证，预览仅当前侧边栏内存。没有付费 AI、自动发送、自动历史采集或 Stage 6B。 |

## 验证

- Dart 全仓静态分析零问题。35 项 Dart 专项与回归测试通过，覆盖浏览器权限、绑定冲突、撤销、跨账号隔离、重启持久化，以及既有工作流、备份和记忆。
- 5 项扩展测试通过，覆盖页面来源、请求超时隔离、数据形状与分页边界、同名聊天的界面切换及主动选择。AOT Host 独立进程另通过 4 项诊断，覆盖 ping、未启用发现、Service 停止、协议版本不匹配。
- 后续单独的 4 项浏览器 Service 专项全部通过，包括实际遍历隔离 SQLite 的 1,000 条客户数据和按关键字只命中 1 条。
- 已组装 `build/chrome-6a/Windows-Dev/` 开发包。复用现有 Windows runner 和原生依赖，配套新编译的 Flutter AOT 快照、资源和 Service 1.4.1。已校验文件，仍需在 Chrome 所在 Windows 账户下实机启动及配对。该开发包含调试所需的当前源码配置，与正式发布包不同。
- Chrome 实际截图位于 `build/chrome-6a/screenshots/`，使用隔离 Chrome Profile 和未连接状态。
- 全量回归 827 通过、3 跳过、5 失败。失败涉及两种窗口尺寸的桌面文件菜单、原 Prototype 退出时限、Windows 凭据写入、依赖真实后台的 Desktop 引导。桌面文件菜单单独重跑为 4 通过、1 失败，640×480 场景仍报 `Bad state: No element`。全量和单独复测在 `build/chrome-6a/full-regression.log` 与 `build/chrome-6a/desktop-file-recheck.log`。
- Chrome 126 隔离 Profile 实际加载扩展，验证 Popup、工作台、跟进抽屉、窄屏布局以及 Side Panel 资源。此 Chrome 环境没有真实 Host 注册。
- 本机用户截图显示 Chrome 已启动 Host，返回 Desktop 尚未完成浏览器发现的状态。Codex 运行账户与 Chrome 使用账户的注册表视图不同，无法在该执行环境完成 Windows Credential Manager 和安装后真实配对验证。
- 真实 WhatsApp 网页、账号切换和聊天选择器兼容性待按用户授权和平台规则验收。视频沿用仓库现有 Jade & Ink 规范，本次没有成功取得参考视频帧。
- 源码保留在工作树。当前环境拒绝创建 Git index lock，无法写本地提交。官网和书稿修改未纳入 Stage 6A。

安装、启用发现和验收步骤见 [Windows 开发安装](chrome/INSTALLATION.md)；技术细节见 [Chrome 架构](chrome/CHROME_ARCHITECTURE.md)。
