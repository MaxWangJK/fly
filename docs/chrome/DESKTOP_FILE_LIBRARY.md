# Stage 6E：桌面文件库入口（开发及验证）

## 使用方式

- [x] 已授权 WhatsApp 网站且启用助手时，输入区上方出现“Fly 文件库”小按钮。
- [x] 显式点击请求本机 Service 唤起已由 Desktop 登记的同一安装。浏览器不能指定程序、参数或文件路径，不查询/预载附件。
- [x] Desktop 使用原文件模块的紧凑布局及原生系统拖出；用户把文件拖进聊天窗口后自行核对并发送。
- [x] 原页面保留在浮窗下方，不通过路由跳转销毁正在编辑的页面；“返回 Fly”、窗口关闭和 Escape 恢复原窗口。
- [x] Windows 原生源码支持同一安装窗口复用、鼠标所在屏幕工作区约束、临时置顶以及恢复原位置/最大化状态；Release编译通过。
- 完整Windows及独立扩展路径、哈希与最终验证见../P1_STAGE_06E_REPORT.md；安装时使用配套完整目录。
- [ ] 真实WhatsApp附件拖放兼容性待用户测试；不宣称已读取或操作真实账号，不自动点击发送。

## 安全与兼容

Desktop通过认证的 `/internal/browser/register-desktop` 登记自身安装；路径和exe摘要留在OS凭据存储，不交给扩展。固定 `desktop_files_open` 需要当前浏览器 `files.list` 权限，执行前重验安装和授权。旧Service未支持时应先打开完整新版Fly；不修改旧数据库或注册。

网页按钮仅观察结构及footer位置，不读取聊天、编辑器文本、账号、cookie或内部Store。它使用独立闭合Shadow DOM，不插入发送逻辑；网页权限撤销、输入区消失或关闭助手时隐藏/移除。后台复验活动tab、来源和documentId。

原插件文件索引/传输兼容代码保留但不再挂载文件库界面。用户已暂停新插件文件库和传输路线；历史性能实验见FILE_PERFORMANCE.md，不是本次交付。

## 已执行验证

- [x] Desktop唤起专项、原业务预览/偏好/Host限额和文件点击拖拽联合14项通过。
- [x] Flutter浮窗打开、重复打开不叠加、关闭恢复原路由1项通过（850×470）。
- [x] 插件最终Node38项通过；真实隔离Chrome两种宽度的合成输入区按钮/可信点击/移除/撤权测试通过。
- [x] 当前Flutter analyze零问题；Windows Release构建通过149.4秒。
- [x] 最终Flutter完整回归913通过/3环境依赖跳过/零失败，21分07秒。
- [x] 独立Windows Profile程序使用内存库实测：原生同安装消息转发/窗口复用、重复打开只保留一个浮窗、临时置顶、关闭恢复原路由、普通位置尺寸及最大化状态，DPI96。见verification/chrome6e_palette_native.json。
- [x] 首两轮检测误用Process.MainWindowHandle取得同进程辅助窗口而非Fly主窗口；修正验证工具按进程+FLUTTER_RUNNER_WIN32_WINDOW枚举，原生产恢复代码无需变更。失败证据attempt1/attempt2保留，不冒称首轮通过。
- [ ] 真实平台拖放、其他原生DPI/多屏、macOS、最终包按阶段报告补充。

## 回滚

此功能没有Schema迁移。关闭网站助手可移除按钮；退出浮窗恢复主界面。最终工件完成前，不替换用户正在运行的原Desktop/Service/Host。原6D基准及6E本地检查点保留。
