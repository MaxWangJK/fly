# Fly 迁移到 MacBook 与 Apple 构建说明

日期：2026-12-08。此次交付目标为 Desktop / Android 2.0.40+76，Service 1.10.0、Schema 28 不变。本文不是 macOS 或 iOS 已通过编译、签名、真机测试的声明。

## 1. 从 E:\workSpace\fly 必须带走什么

建议把源码项目复制为 Mac 的 `~/Projects/fly`，不要把 Windows 安装目录当成源码。

|目录或文件|用途与必要程度|
|---|---|
|`lib/`|必需，桌面与手机业务、界面、数据库及已生成的 Drift Dart 文件|
|`bin/`|必需，正式 Fly Service 与 Native Host 入口|
|`packages/`|必需，pubspec 的本地路径依赖，不能漏掉|
|`assets/`|必需，pubspec 中声明的图像、书籍种子、许可等资源|
|`resources/`|必需，服务提示词、Schema 和其他运行资源；不能只拷 Flutter 图片|
|`macos/`|构建 Mac 桌面软件必需，包含 Runner、Xcode 项目、权限与 Swift 原生实现|
|`ios/`|构建 iPhone/iPad 软件必需；只编译 Mac 桌面时不直接使用|
|`pubspec.yaml`、`pubspec.lock`|必需，包定义及依赖锁定，保留原版本，不执行无关升级|
|`analysis_options.yaml`、`.metadata`|保留，静态规则与 Flutter 工程元数据|
|`scripts/`、`tool/`、`test/`|完整开发与验证必需；其中有 macOS helper 打包脚本|
|`AGENTS.md`、`FLY_PROJECT_HANDOFF.md`、`docs/`|交给其他电脑的 AI 接续开发时必需，包含架构、限制与未验证项|
|`license_tools/public_key.txt`|沿用现有发行配置时保留，这是公开验证材料，不是授权签发私钥|
|`.git/`、`.gitignore`、`.gitattributes`（存在时）|希望保留本地提交、分支、标签和回滚能力时必须复制，包括隐藏文件|
|`android/`、`windows/`、`installer/`|仅编译 Apple 平台时不是直接输入，但建议保留，以维持整个跨平台项目|
|`extensions/fly-copilot/`|继续维护 Chrome 插件时保留；Flutter 的 Apple 构建不会自动完成 macOS Native Host 配套|

不要恢复用户已经删除的 `extensions/fly-chrome/`。`fly-chrome1/2`、其他实验插件、官网、独立书稿和本次 Word 资料不是 Apple 应用编译必需项，可按个人需要另行带走，不能当运行依赖。

最稳妥的做法是保留项目上述源码与文档，排除可再生成缓存。只复制 Git 已跟踪文件不一定包含本地未提交新增源码、私有发行配置或业务备份；本次修改也需要一并带走。

## 2. 可以不带的构建缓存

- `build/`、`.dart_tool/`：在 Mac 重新生成；Windows 的生成配置不能作为 Mac 编译依据。
- `dist/`、`artifacts/`、`private_symbols/`：不是编译输入。旧安装包与调试符号可以另行归档。
- `android/local.properties`、Android `.gradle/`、平台生成的 `ephemeral/`、Pods、临时链接目录：都是特定机器或可再生成内容。
- 插件 `node_modules/`（如存在）、测试临时 Profile、截图夹具数据库和日志不必迁移。
- 不复制 Windows Flutter SDK 的缓存到 Mac。Mac 需要与芯片对应的 Flutter SDK 和本机 Xcode 工具链。

以上是“复制时排除”的说明，不授权删除原电脑中的文件。复制完成前保留原项目与原备份。

## 3. 私有配置要单独保管

- 本机已有书籍需要保持可解读时，原 `license_tools/private/book_build_defines.json` 属于发行配置，须私下安全迁移，不能上传 Git、发给其他 AI、写入说明文档或日志。此文不包含其内容。
- Apple 构建不需要 Android 的签名私钥；如果以后仍在 Mac 发行 Android 更新，必须另外安全保留原 Android 签名身份，不能生成替代身份。
- 授权签发私钥不需要交给普通编译机器。Apple 签名证书和配置应由开发者在 Mac 的钥匙串/Xcode 中管理。
- AI API Key 不在普通源码与业务备份中迁移；Mac 使用者在正式界面重新保存到自己的系统安全凭据存储。手机不提供 AI 功能。
- `.git/` 包含历史；对外发源码前仍应审查历史是否存在不应公开的信息。

## 4. Git 是否需要切换

本轮检查分支为 `codex/fly-2-sync`，本地基准为 `3f1ab19`。本轮变更按用户要求保存为本地 Git 提交，未推送远端；迁移时复制当前完整项目及 `.git`，不要只依赖远端仓库。

如果完整复制了隐藏的 `.git/`，本地分支、提交和标签会随目录保留，通常不需要人为切回 1.0 或重新初始化。未提交修改也必须复制，Git 不会替代文件传输。

在 Mac 的项目目录执行只读检查：

```sh
git status --short
git branch --show-current
git log -1 --oneline
```

与原电脑结果核对。不要使用 `reset --hard`、`clean` 或切到旧版本来“修复环境”。如果没有复制 `.git/`，源码仍可能编译，但本地历史、分支和标签不会自动存在。GitHub 上的版本不一定包含尚未推送的本地工作。

## 5. 业务数据与源码是两件事

当前正式业务数据在 `E:/workSpace/fly2.1`，不是本源码目录。仅复制 `E:/workSpace/fly` 不等于客户、订单、任务和文件已迁移。

需要带数据时，先在 Fly 保存编辑并生成完整业务备份，明确区别于只含数据库的备份。不能直接复制正在写入的 SQLite/WAL 文件，也不要复制当前 Service 的锁、连接凭据或运行时发现文件来继续使用。

原数据目录和合并前备份都保留。Mac 端完整备份恢复、旧 Windows 绝对路径转换、文件打开、权限持续访问与书籍配置必须实测；当前不能承诺把 Windows 数据根原样复制后所有附件路径自动适配。优先在隔离副本验证，不直接拿唯一原始数据做试验。

## 6. Mac 开发环境与固定 SDK

当前 Windows 项目实际 SDK 为 Flutter **3.47.7**，Dart **3.13.5**，Flutter revision `abaf9c523780a608bd46686fd5e53740a07077f8`；`pubspec.yaml` 要求 Dart `^3.13.2`。在 Mac 安装相同版本或核对到相同 revision 的 SDK，不使用更旧 SDK 或无关大版本升级替代。

Flutter 官方说明要求 macOS 本机构建使用 Xcode；原生 Flutter 插件通常还需要 CocoaPods。请按照官方文档安装适配当前 macOS 的 Xcode 与 CocoaPods：

- [macOS 环境准备](https://docs.flutter.dev/platform-integration/macos/setup)
- [macOS 构建与发行](https://docs.flutter.dev/deployment/macos)
- [iOS 构建与发行](https://docs.flutter.dev/deployment/ios)

检查工具链：

```sh
export FLUTTER_ROOT="$HOME/SDKs/flutter"
export PATH="$FLUTTER_ROOT/bin:$PATH"
flutter --version
flutter doctor -v
flutter devices
```

如果 Xcode 初次安装尚未初始化，按官方步骤选择命令行工具、运行首次设置并阅读接受许可证。设备应识别到 `macos`。发布到 App Store/TestFlight 还需要相应 Apple 开发者账号、Bundle ID、签名和审核准备，能本机编译不等于能发布。

## 7. 先验证，再编译 Mac 桌面

在源码目录运行：

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub test/navigation_today_mobile_20261208_test.dart
```

保留 `pubspec.lock`。若本机原生插件或依赖不兼容，记录具体错误并按模块处理，不改数据库或重建用户库来绕过编译问题。常规可先 `flutter run -d macos` 检查 UI；正式桌面启动仍依赖配套 helper，不能把 debug 页面打开当成完整验收。

沿用当前测试版发行开关的 macOS Release 命令示例：

```sh
flutter build macos --release \
  --build-name=2.0.40 --build-number=76 \
  --dart-define=FLY_APP_VERSION=2.0.40+76 \
  --dart-define=ENABLE_LOCAL_LICENSE=false \
  --dart-define=ENABLE_KNOWLEDGE_HUB=true \
  --dart-define-from-file=license_tools/private/book_build_defines.json
```

这不是新的商业授权或商店发布配置。私有书籍配置必须先按上节安全准备；没有该配置时，应由后续开发者明确选择关闭对应能力的测试构建，而不是生成新密钥使原书籍失效。

## 8. 必须配套 Fly Service，不能只复制一个 app

仓库已有 `scripts/build_macos_local_service.sh`。先找到 `build/macos/Build/Products/Release/` 中真实 `.app` 名称，然后执行：

```sh
sh scripts/build_macos_local_service.sh \
  build/macos/Build/Products/Release/fly.app
```

文件名以实际产物为准，不能假定显示名大小写。脚本仅限 macOS，使用 `FLUTTER_ROOT` 中的 Dart 构建 Service，并把 bundle 的 bin、lib 拷入应用 Helpers。不能拿 Windows 的 `fly_service.exe` 或 SQLite DLL 给 Mac 使用，也不能只复制一个 helper 可执行文件而漏掉其原生库。

该脚本不自动完成 Apple 分发：还需核对原生依赖与商业再分发许可、补充需要的运行资源和许可材料、嵌套二进制与动态库签名、主 app 签名和校验。拷入 helper 后原 app 签名可能失效，必须按最终完整包重新处理。

## 9. Apple 平台尚待完成的实际验收

当前 `macos/Runner/Release.entitlements` 开启 App Sandbox 与网络客户端/服务端权限。不能因为存在 helper 脚本和 LaunchAgent 代码，就声称沙盒下的用户级后台常驻、独立进程、数据目录、钥匙串和签名已运行通过。

- [ ] 固定 SDK 在 Apple Silicon / 所需 Intel 目标上实际构建。
- [ ] 最终 helper 可启动、关窗继续、重开复连、单实例、停止和登录启动。
- [ ] 仅本机认证接口可用，无默认局域网业务暴露。
- [ ] 沙盒目录权限与持久访问、本机凭据、路径迁移、完整备份恢复。
- [ ] 本地同步、拖入/拖出文件、默认程序打开、视频关闭后资源释放。
- [ ] 当前导航拖动、客户当天保留和基本业务回归。
- [ ] Chrome macOS Native Messaging 配套安装与信任注册；Windows Host 验收不能替代。
- [ ] 最终嵌套签名、外部分发的公证/Gatekeeper 或商店签名流程。

若 Sandbox 与现有独立后台架构产生冲突，应说明用户级 helper/签名/分发方案并在 Mac 验证，不在 Windows 上盲改权限或移除安全边界。

## 10. 如果“苹果软件”指 iPhone/iPad

使用同一源码的 `ios/`，不使用 `macos/`。当前项目 Bundle ID 为 `com.flyproduct.fly`，须在 Xcode 中选择自己的开发团队，核对已有身份与能力。不要为了消除签名报错随意更换已经分发的应用身份。

手机产品只保留客户、订单、任务、文件和电脑连接同步等基础能力；本轮手机 AI 客户端关闭，没有模型配置或分析入口。

可先在 Mac 做不签名构建检查：

```sh
flutter build ios --release --no-codesign
```

这是编译检查，不是可安装 IPA。要真机安装或 TestFlight，按官方 iOS 流程处理 Xcode、签名、描述文件与 `flutter build ipa`。iOS 的相机、相册、文件权限、本地网络发现/连接、横竖屏和应用后台行为必须真机验证。iOS 不运行桌面常驻 Service。

## 11. 本轮交付边界

- [x] 文件迁移清单、固定 SDK 信息、现有 helper 脚本与工程权限审查。
- [x] 提供 macOS / iOS 分开的准备与构建步骤。
- [ ] MacBook 实际构建、签名、沙盒、后台服务、iPhone/iPad 真机验收：本环境为 Windows，未验证。

不要因为本文列出了命令就勾选上述未验证项目。首次在 Mac 成功后补充真实日志、环境版本和产物校验。
