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
