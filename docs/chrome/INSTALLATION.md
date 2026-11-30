# Stage 6C Windows 完整开发包安装与升级

当前：Desktop **2.0.35+71**、扩展 **0.3.0**、Service **1.6.0**、Native **Protocol1**、数据库 **26**。本轮保留固定扩展ID `aedkbfkpaakddjnknbdaehlnlcbfkeia`、Host `com.flyproduct.workspace.dev`、原Profile/配对/凭据；没有自动改用户注册、生产目录或旧后台，不推送或部署。最终构建/校验结果见 `docs/P1_STAGE_06C_REPORT.md` 与包内 VERSION_MANIFEST.json。

完整目录：`E:\workSpace\fly\build\chrome-6c\Windows-Dev\`。ZIP：`E:\workSpace\fly\build\chrome-6c\Fly-Chrome-6C-Windows-x64-2.0.35-build71.zip`。解压后运行 `Windows-Dev\fly.exe`；整个目录需要一起移动，保留全部DLL、data、fly_service、native-host、chrome-extension及许可证。它是完整开发包，不是签名安装器，不能只复制exe。

1. 保存工作并备份业务目录；使用旧Fly设置正常停止旧Service并退出旧窗口，保留旧完整包。不要直接杀其他进程、删数据或清空Credential Manager。
2. 先以隔离数据目录验证新完整目录，再由用户选择原数据目录。6C没有新Schema迁移，26库保持；若从25升级仍执行已有根锁/Backup API升级前快照机制，旧25程序不能盲开26库。
3. 保持原Chrome Profile及扩展public key。已有解压扩展先备份原加载目录、关闭Chrome，将新chrome-extension代码替换进原加载目录后重新加载；不卸载扩展、不清浏览器存储。新加载源可选完整包chrome-extension目录。
4. 先只读检查现有Native Host：

```powershell
./chrome_native_host.ps1 -Action Check
```

文件/快捷工具需同时更新Host和Service；旧Protocol1本身相同不代表具有fileBridge/quickTools能力。确需切换时，用户关闭Chrome后明确执行：

```powershell
# 没有已有注册时
./chrome_native_host.ps1 -Action Install -Executable ./native-host/bin/fly_chrome_host.exe
# 已检查旧注册且明确切换到这个完整目录时
./chrome_native_host.ps1 -Action Install -Executable ./native-host/bin/fly_chrome_host.exe -ReplaceExisting
./chrome_native_host.ps1 -Action Check
```

替换会保存旧清单路径以便回滚；本轮测试没有替你执行Install/ReplaceExisting。必须使用实际运行Chrome的同一Windows用户，不因其他账户看不到注册就判断丢失。

5. Desktop设置→后台服务→浏览器配对，启用当前业务目录发现；原Profile可继续原配对，但新文件、Quick AI、话术、客户行动和媒体权限均需逐项明确授予，默认不选。新Profile不能自动接管其他Profile私有历史。不要把Desktop SQL token给Chrome。
6. 基础文件浏览/话术不需要AI。翻译/润色在回复工具或Workspace Tools打开；用户在已有Desktop AI设置亲自配置BYOK凭据/模型及必要业务授权，Chrome不保管Key。默认独立文本不读客户历史；可选背景、术语、附件和费用必须逐次核对。
7. 在WhatsApp标签页点击Fly工具栏图标授权当前页，客户页人工核对账号和联系人后绑定。Service连通和页面授权是两种状态；无法核对身份时不要采集或给当前客户写入。
8. 文件页可查找/收藏/多选，核对文件和目标后下载。≤20MiB使用有界Blob，较大文件需浏览器支持并由用户选择保存位置，否则明确提示不支持。下载/准备成功不表示发送成功；直接附件注入/草稿填入尚未通过真实平台验收，使用复制/下载后手动添加并自行发送。
9. 客户行动中，记录已完成沟通、未来跟进日期、任务、备注各自选择；采购需求需选择原始消息。预览列出所有改动，再确认保存；超时保留同一请求，不反复新建。网页收集在工具栏弹窗主动发起，编辑公开信息、检查重复候选，选择新建或仅添加来源备注，不自动合并/开发/发送。
10. 图片与语音支持主动选PNG/JPEG/GIF/WebP、PCM WAV/MP3，≤7MiB/音频≤5分钟。先预览并导入本机AI附件，再确认具体模型/附件/费用；已登记能力不代表真实Provider效果验收。转写后可主动进入翻译，仍需另次确认，不自动串联收费。网页/区域截图保存至客户附件尚未实现。

回滚：保存/备份并停本次Service，保留新版完整目录与26数据，可回到6B基准c888aca的完整包；本轮没有新增Schema。若回到更早25程序，必须使用对应升级前快照的隔离目录，不能直接开当前26库；旧快照不含之后的新数据。Host由用户按原清单恢复，保留Profile和OS凭据，不整体清空。

真实WhatsApp、真实Provider/账单、Chrome大文件保存选择器、干净Win10安装、macOS等未验证范围以报告为准。合成UI截图、AOT原生链路和真实账号是分开的验收证据。

以下为6B/6A历史安装记录，版本、路径及当前支持范围以上面6C说明为准。

# Stage 6B 历史安装与升级

当前源码版本：Desktop2.0.34+70、扩展0.2.0、Service1.5.0、Native Protocol1、数据库26。

目标完整目录：`E:\workSpace\fly\build\chrome-6b\Windows-Dev\`；打包结果以最终报告和VERSION_MANIFEST.json为准，构建进行中不视为已生成。

1. 先保存工作，使用旧Desktop设置正常停止旧Service并关闭窗口；保留业务数据目录及原完整软件包，不删除凭据、不重置扩展存储。没有必要为此次更新改变扩展public key或ID。
2. 先用隔离数据目录验证新包，再运行新目录的fly.exe。需要旁边全部DLL、data/与fly_service/，不能单独复制exe。首次打开旧25库会持根锁创建Backup API升级前快照；失败恢复原文件并保留失败副本。
3. 保持原Chrome Profile。首次加载目录为新包chrome-extension/（源码extensions/fly-chrome/）；稳定ID `aedkbfkpaakddjnknbdaehlnlcbfkeia`。已有扩展请先备份原源码目录，关闭Chrome后将新扩展代码替换到原加载目录，再在扩展页点击重新加载；不卸载扩展、不删除Profile、不清除扩展存储。这样保留原随机Profile身份及配对。
4. 在与Chrome相同的Windows账户打开PowerShell，先检查Host，不自动修改注册：

```powershell
./chrome_native_host.ps1 -Action Check
```

旧Protocol1 Host仍可配对/读Workspace。6B聊天需要新Host的chatHistory能力；若检查表明需切换，关闭Chrome后由用户明确执行：

```powershell
./chrome_native_host.ps1 -Action Install -Executable ./native-host/bin/fly_chrome_host.exe
# 仅当已有注册指向其他完整旧包且确实要切换时：
./chrome_native_host.ps1 -Action Install -Executable ./native-host/bin/fly_chrome_host.exe -ReplaceExisting
./chrome_native_host.ps1 -Action Check
```

ReplaceExisting记录旧清单路径以便回滚，不删除浏览器Profile或配对。若当前执行账户看不到用户已有注册，应改用实际Chrome账户检查，不据此认为注册已丢失。卸载仅移除开发Host的HKCU键：`./chrome_native_host.ps1 -Action Uninstall`。

5. Desktop→设置→后台服务→Chrome浏览器配对，启用当前目录发现。原目录原配对继续使用；新增聊天/分析/记忆权限必须逐项勾选，不能靠旧customers.read或chat.bindings.write自动获得。新配对需核对短期码；可拒绝/撤销。
6. Desktop的AI设置先配置用户自己的Provider/密钥及客户/聊天/可选记忆的Provider业务授权。Chrome只显示已启用且有Key的文本模型，不保存Key。没有Key不影响基本业务管理。
7. 打开WhatsApp Web，在该标签页主动点击工具栏Fly图标，再打开Copilot。Service connected不表示页面已经授权。到客户页人工确认账号及联系人的国际号码，查找/绑定真实客户。无法确认当前账号时不要采集敏感内容。
8. 分析页选择/粘贴/导入范围，预览后确认保存。已渲染范围不等于平台全部历史；没有自动滚动。再选模型/用途，检查出站内容、数量、预算与未知费用，按批确认。查看本机历史/缓存不产生模型请求。
9. 回复可编辑/复制后自行核对发送；输入框插入未实机验收，保持关闭。需要中断可停止采集或取消Job；取消可能仍有供应商费用。

回滚：先备份当前26库及关联文件并停服务，保留新包/新数据；旧25程序只能使用升级前25快照的隔离目录。代码替换不是数据库降级，升级后的聊天/编辑不在旧快照中。旧Host完整包保留，可由用户重新安装原清单；不要整体清空Credential Manager。

构建：固定SDK执行正式Flutter Windows release、scripts/build_local_service.ps1和dart build cli --target bin/fly_chrome_host.dart。最终脚本组装完整包与SHA256清单；绝不使用旧AOT快照冒充新Desktop。

以下为6A历史安装说明，遇到版本或路径冲突以本节和6B最终报告为准。

# Windows 开发安装

## 已注册 Host 但 Chrome 提示启用发现

看到 **Open Local Service settings in Fly Desktop and enable browser discovery** 时，Chrome 已经启动了 Host。打开含浏览器配对界面的 Fly Desktop，在 **设置 → 后台服务 → Chrome 浏览器配对** 中点击 **启用当前目录的浏览器连接**。如果设置里没有 **Chrome 浏览器配对**，先保存并从旧版设置停止后台，关闭旧窗口，再打开 `build/chrome-6a/Windows-Dev/fly.exe`。运行时需要旁边的整个目录。

然后在 Chrome 点击 **Refresh** 和 **Pair with Fly Desktop**。回桌面点 **刷新配对请求**，核对配对码并选权限。WhatsApp 需要读取客户、读取关联，修改还需要建立或解除关联权限。保存后回 Chrome 点 **Refresh**。

此流程适用于有可写 Windows Credential Manager 和当前用户注册表权限的 Windows。先使用新建的隔离数据目录做首次验收。

1. 使用项目固定 Flutter/Dart SDK 构建当前代码。现有 Windows Release 构建脚本负责生成完整 Flutter 应用和匹配的 `fly_service` 目录。Stage 6A 的客户关联需要 Desktop 配对界面和 Service 1.4.1。
2. 构建 Native Host，保留整个 `bundle` 目录。当前开发版固定扩展 ID 为 `aedkbfkpaakddjnknbdaehlnlcbfkeia`。

   ```powershell
   D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe build cli --target bin/fly_chrome_host.dart --output build/chrome-6a/host
   ./scripts/chrome_native_host.ps1 -Action Install -Executable build/chrome-6a/host/bundle/bin/fly_chrome_host.exe
   ./scripts/chrome_native_host.ps1 -Action Check
   ```

3. 在隔离的 Chrome Profile 打开 `chrome://extensions`，启用开发者模式并加载 `extensions/fly-chrome`。从扩展弹窗进入工作台或打开 Side Panel。
4. 在 Fly Desktop 的后台服务设置中展开 **Chrome 浏览器配对**，启用当前目录的浏览器连接。在 Chrome 请求配对，在 Desktop 刷新请求，核对配对码并勾选所需权限。回到 Chrome 点击 Refresh。
5. 在客户或任务页面查找隔离库的测试记录。随后从 Desktop 去掉该阅读权限，在 Chrome 刷新，确认后续读取被拒绝。撤销配对后，状态应回到待配对。

当前注册的协议 1 Host 可继续用于配对。若要替换为上面新构建的 Host，先退出 Chrome，再用脚本卸载旧注册并安装新路径。需要回滚时，在 Desktop 撤销权限，再运行 `./scripts/chrome_native_host.ps1 -Action Uninstall`。该脚本仅移除开发版注册项。

发布版需要独立扩展 ID、独立 Host 名称、注册清单和签名验证。macOS 尚未实现并验收 Native Host。Chrome 扩展页可打开并显示连接状态，注册脚本当前面向 Windows。

## 真实模型验收的密钥配置

- [ ] 本轮未执行收费模型请求：工具通道传递明文测试密钥被自动审批拒绝，0次Provider调用，未尝试绕过。请不要在聊天或终端工具参数中继续发送密钥。
- [ ] 如需完成真实Provider验收，用户应在新包的隔离测试数据目录中，通过已有AI设置界面亲自配置测试密钥（OS凭据），再按明确预算继续验证；不能据Mock或页面连接色宣称已通过。
