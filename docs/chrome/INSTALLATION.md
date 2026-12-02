# 当前 Stage 6E 安装入口（2026-12-02）

新版目标Desktop2.0.37+73 / Extension0.5.1 / Service1.8.0 / Host1.1.0，Schema26/Protocol1不变。完整交付路径与哈希以`docs/verification/chrome6e_builds.json`、`chrome6e_extensions.json`和阶段报告为准，工件不存在时不得当已交付。

先阅读同目录`UPGRADE_AND_RECOVERY.md`。保留原Profile/固定扩展ID与数据目录；主动停止旧后台后使用新版完整Windows目录，再运行配套升级入口并在Desktop明确确认组件验证/授权迁移。标准包不接管新标签，可选NewTab变体由用户明确选装。

插件文件库/内存传输已按用户要求暂停。WhatsApp页面“Fly文件库”打开原桌面文件模块的紧凑置顶窗口，用户原生拖拽、自行发送；不预载业务附件，不宣称真实平台已验收。真实账号操作仍由用户测试。

以下6D说明保留作旧版回退资料，不能当成新版路径或版本。

---

# Stage 6D 安装、权限与用户验收

当前 Desktop **2.0.36+72** / Extension **0.4.0** / Service **1.7.0** / Schema **26** / Native Protocol **1**。固定ID `aedkbfkpaakddjnknbdaehlnlcbfkeia`、Host `com.flyproduct.workspace.dev`、原Profile和配对不变。完整包必须整个目录使用，不能只复制exe。

## 先只测试插件修复

1. 保留旧扩展加载目录及原Chrome Profile。将 `build/chrome-6d/chrome-extension/` 中的文件复制进原解压加载目录；在 `chrome://extensions` 对原Fly点“重新加载”，确认版本0.4.0和固定ID。不卸载扩展、不清Chrome storage、不自动重配对。
2. 刷新原WhatsApp网页，打开一个有权处理的聊天。点Chrome工具栏Fly→网站连接→WhatsApp“授权访问”，在Chrome原生弹窗同意。若已授权则不再次弹窗。扩展站点访问/企业策略限制需用户自行检查。
3. 打开Copilot，点“检查当前会话”，检查标题，再到客户页人工核对本机账号与联系人国际号码。搜索并绑定已有Fly客户；不要仅凭标题猜测身份。
4. WhatsApp页面授权、诊断、旧绑定可搭配Service1.6/6C Host先测。Messenger/Facebook/Business及截图保存必须升级Service1.7；原6C Host的fileBridge/quickTools/Protocol1可以继续用，无需无故重注册。更老Host需先Check再用户决定升级。没有Schema迁移。
5. 网站连接→诊断当前网页→复制脱敏诊断。Service未连接不等于网页未授权；DOM不匹配用人工身份与导入。若用户未授权Fly业务权限，在Desktop后台服务浏览器授权中逐项开启。AI仍需独立Provider出站授权和费用确认。

## 使用完整Windows开发包

目录 `build/chrome-6d/Windows-Dev/`，ZIP `Fly-Chrome-6D-Windows-x64-2.0.36-build72.zip`。保留旧完整包和业务备份，保存工作后由用户通过旧Fly设置正常停止旧Service及窗口，再启动新目录的fly.exe。不要直接用任务管理器杀其他Service，不覆盖正在使用的安装目录。先选隔离目录测试，随后由用户选择原Schema26业务目录。Desktop和Service需配套。

先在包目录只读检查：

```powershell
./chrome_native_host.ps1 -Action Check
```

仅当确认旧Host缺能力或要主动切换到新完整目录，由用户关闭Chrome并选择执行：

```powershell
./chrome_native_host.ps1 -Action Install -Executable ./native-host/bin/fly_chrome_host.exe -ReplaceExisting
./chrome_native_host.ps1 -Action Check
```

首次无注册时不加ReplaceExisting。脚本保留旧清单路径用于回滚；开发过程没有替用户执行注册或停止原后台。必须使用原Chrome同一Windows账号，保留原Profile及OS凭据。

## 新能力操作与验收

- [ ] WhatsApp：先拒绝授权确认无循环，再主动授权；核对标题和客户，预览选中文字/已渲染消息，切换聊天、刷新、重载扩展并再检查。群聊不自动绑定。
- [ ] Messenger、Facebook、Business Inbox各自授权；人工核对平台账号/联系人公开标识，选择同一Fly客户。多聊天需先点击目标聊天输入框，不确定时手动导入。Business范围为 https://business.facebook.com/latest/inbox/。
- [ ] 关联同一客户后看已关联渠道；各渠道保存少量合成测试聊天，核对原文和检查点分离。仅已确认记忆可选共享，收费分析仍主动预览/确认。本阶段开发未调用真实Provider。
- [ ] 进入不支持网页侧栏可隐藏；用户主动点工具栏Popup时为当前tab预备侧栏，随后可显式打开独立工具/截图；Chrome打开侧栏需要用户手势，不保证自动展开。独立Workspace工具继续可用。
- [ ] 撤销某站点权限应停止该页访问、清理本扩展入口，保留本地记录。Service业务撤权另行测试，不混淆两者。
- [ ] 截图：在目标普通HTTP(S)网页点工具栏Fly→截图并保存；侧栏预览，设置X/Y/宽/高→预览裁剪，命名.png，选文件夹（需files.list）或当前绑定客户（需客户/绑定权限），最后确认本机保存。默认主页，新scope files.screenshots.write需Desktop显式授权。只截当前可见页，≤7MiB、≤8192边长/24MP，不自动分析、不自动读取其他标签页。若未授临时activeTab，在原页再次点工具栏图标。截图内可能有私人信息，保存前自行核对并裁剪。
- [ ] 文件多选下载、暂停/恢复/取消，核对目标后使用平台原生附件添加；草稿复制后手动粘贴并核对。直接填入/附件注入未验，关闭。下载成功不代表发送成功。

本轮用户要求不再操作其Chrome，以上原生浏览器及真实账号均待用户验收；没有本轮真实平台截图，不用合成图冒充。

## 回滚

保存新工作并备份，由用户正常停止新Service/退出Desktop；恢复旧完整6C目录和扩展备份，保留原Profile/OS凭据。若曾主动换Host，用旧包脚本Check后明确恢复旧清单。Schema仍26，不需要降级数据库；旧6C只认识WhatsApp，不能让旧程序误处理新平台上下文。旧包不会显示新增截图权限/Meta入口，原文件和聊天保留。不要回滚到只支持Schema25的版本盲开26库。

旧6C缺少本次来源换绑失效及活动文件续期修补。回滚后暂停聊天AI分析/派生记忆复用，保留原数据，仅用基础管理和导出；重新升级6D后再恢复这些入口。
