# Stage 6E：升级与回退

目标组件：Desktop 2.0.37+73、扩展0.5.1、Service1.8.0、Host1.1.0、Schema26、Protocol1。固定扩展ID和Host名保持不变。使用完整Windows目录，不能只复制fly.exe。

## 从已有安装升级

1. 在旧Fly保存编辑内容，保留原安装目录和业务数据备份；在设置中主动停止旧后台服务，再退出旧Fly。
2. 完整解压新版Windows包到新目录，保留旧包用于回退。不要覆盖业务数据目录，不删除数据库、Chrome Profile或扩展存储。
3. 保存浏览器中的工作并自行关闭Chrome；双击新版目录的`Upgrade-Fly-Browser.cmd`，核对提示后确认。工具会校验FILES.sha256，安装按摘要命名的完整Host目录并保存原注册信息；它不强杀Chrome或后台，不修改业务库或凭据。
4. 运行新版完整目录中的fly.exe。它登记本安装的桌面文件库入口。在设置→后台服务→Chrome浏览器助手，明确启用自动连接；已开启的用户点击“更新后重新验证配套浏览器组件”。确认迁移已有授权才增加V3订单操作/财务权限，撤销记录保持。
5. 将独立扩展标准包解压到原加载目录，或在chrome://extensions对原Fly选择对应新版目录并重新加载。确认ID仍是`aedkbfkpaakddjnknbdaehlnlcbfkeia`、版本0.5.1。不要卸载以清除存储，不要求日常重新配对。
6. 打开需要使用的聊天网页，由你点击授权该网站；刷新后测试。网站授权、Fly业务授权、Provider出站/费用确认仍分开。点击WhatsApp输入区附近的“Fly文件库”，打开桌面浮窗后手动拖拽文件并自行发送。

标准包不接管New Tab。可选`-newtab.zip`仅通过静态manifest覆盖新标签页；由用户明确选择并按Chrome提示确认。两种变体使用同一ID，选择其中一种，不能当两款扩展同时安装。更换变体保留原Profile/ID，勿删除存储。

## 检查与故障恢复

- `powershell.exe -NoProfile -File .\upgrade_chrome_components.ps1 -Action Check -BundleDirectory .`为只读检查。
- 若原Host缺文件/工具能力，问题在注册组件版本；若可信父进程检查失败，查看脱敏诊断中的parentProof/hostDigest，不通过降低签名校验解决。
- 系统验证保持五秒期限；超时拒绝授权，十秒后下一次显式检测可重试。NativeHost仅使用系统PowerShell及系统模块，不更改全局PSModulePath或执行策略。
- 隔离真实Chrome Native Messaging自动连接、任务确认写入、关闭/重开后自动重连已验；命令行临时加载的自动启动事件未观察到。实际安装后的启动/会话恢复、真实账号DOM/附件及原安装升级仍需用户验收。
- 组件版本不匹配时，先保存编辑、主动停止旧后台并改用同一完整包；不要混用新的插件和旧的Service/Host。
- 重复运行同一版本升级保留最初的回退目标。隔离测试已执行真实文件安装/随机注册键切换、重复升级、回退及损坏包拒绝；仅测试副本更换固定Host名，并模拟“Chrome已关闭”保护，不操作用户Chrome。这不是原安装或干净Win10升级验收，见verification/chrome6e_upgrade.json。

## 回退

保存工作，自行关闭Chrome和Fly，并主动停止新版后台。运行`upgrade_chrome_components.ps1 -Action Rollback`，核对后确认恢复工具记录的原Host注册；再使用原完整Desktop/Service/扩展组合。先在新版UI停用可信自动连接；需要旧版手动授权时明确撤销/重新授权，不清业务库。

本轮没有Schema变更；旧ID和业务关系保留。代码回退不会删除本轮新建任务/订单。原Profile、OS凭据及数据备份必须保留；工具不会替用户删除它们。本轮不推送、发布、部署或进入Stage7。
