# Fly Service：S0 本机健康检查原型

这是独立的纯Dart包，不依赖Flutter或Drift，无外部生产依赖。只提供认证`GET /v1/health`，没有业务数据访问、AI、浏览器授权、LAN或持久化。Fly App不会自动启动它。不是可安装的Windows Service或macOS LaunchAgent。

## 开发与运行

- [x] 默认127.0.0.1随机端口，不提供监听地址覆盖。
- [x] 256位随机临时令牌，固定`health.read`能力，UTC到期且最长10分钟；到期/撤销拒绝，timer关闭监听。
- [x] 默认拒绝Origin（包括null）与浏览器fetch metadata；Host必须为本机地址及实际端口。没有CORS授权。
- [x] 健康接口无请求体，非GET/未知路由/URL token拒绝，响应no-store/nosniff，错误不回显头或正文。
- [x] 接收父进程私有stdin管道的一行bootstrap（UTF-8，最多1024字节），父进程保留管道。输出只有ready/endpoint/apiVersion/capabilities；stdin后续输入或EOF即停止。
- [x] 不接受命令行参数，不从环境变量/文件读写秘密。正式的OS凭据Broker、配对、客户端scope和持久撤销不在S0范围内。

先在此目录运行`dart pub get --offline`；包没有需要下载的第三方依赖。父进程用`Process.start(dartExecutable, ['bin/fly_service.dart'])`启动，或启动此包编译出的可执行文件。父进程先调用`ServiceSession.generateToken()`在内存生成token，再通过stdin写入JSON并flush：

```text
{"token":"<in-memory canonical base64url 32 random bytes, without padding>","expiresAt":"<UTC RFC3339, now + at most 10 minutes>"}\n
```

上面是协议示意，不能用占位符运行；不要在交互shell/聊天/日志中填入真实Key或令牌。stdin bootstrap是原型父子进程会话，不是Chrome Native Messaging二进制协议，也不是AI API Key。

父进程读取ready中的endpoint后，请求`GET /v1/health`并带`Authorization: Bearer <memory token>`。保持stdin打开，完成后关闭stdin并等待退出。未配对浏览器即使有token也会被Origin门禁拒绝，不能直接在浏览器打开当作控制台。

在**此包目录**执行`dart compile exe bin/fly_service.dart -o build/fly-service.exe`可得到本机可执行文件（先创建build目录）；不能在含Flutter/native hooks的根包随意编译服务。macOS版本必须在Mac编译和验证。

## 验证与后续

从Fly根目录运行`flutter test --no-pub test/local_service_prototype_test.dart`，其中既测试真实HTTP也启动独立Dart子进程，不打开用户数据库。本轮还单独验证Windows AOT可执行文件。

- [ ] 生产安装/签名/自动启动/崩溃supervisor/OS权限和凭据桥接。
- [ ] 单实例/数据根目录锁、业务仓储与受控命令、Native Messaging桥接。
- [ ] 网络安全完整审查（例如连接级DoS、header限额、限流）与生产服务兼容性，不把16个请求处理并发上限宣称完整DoS防护。

设计与门槛见[架构](../../docs/ARCHITECTURE.md)和[任务清单](../../docs/DEVELOPMENT_TASKS.md)。删除/撤销本原型不改变schema21或用户业务。单元测试里的随机token是合成数据，不写入业务备份。
