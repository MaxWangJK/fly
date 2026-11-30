# Stage 6B Windows 开发包安装与升级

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
