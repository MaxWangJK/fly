# Fly 本机 API v1

P0第三阶段扩展：Service1.1.0保留protocol1/schema24；GET status/version/health新增features，AI configuration新增businessAccessVersion。业务只读、范围预览、权限和分析历史全部在desktop专属/v1/ai/business下，详见[完整工具与输入输出](AI_BUSINESS_TOOLS.md)。不向business身份或AI开放desktop SQL通道，未知能力需要提示升级重启，不能静默假设同schema已支持新API。

- [x] schema24增加 `/v1/ai/`，仅desktop身份，见[AI接口](AI_PROVIDER_DESIGN.md)。AI输入附件上传允许10MiB JSON，其他请求1MiB。
- [x] `POST /v1/customers/query`、`POST /v1/tasks/query`提供原UI受控筛选/分页，无SQL参数。
- [x] `GET /internal/integrity`仅desktop，检查完整性及外键；维护不能绕过活动AI和其他窗口保护。

只接受经过认证的 loopback HTTP。端口由发现文件获得，不写死；密钥只能从 OS 凭据库读取。禁止 URL token、跨站 Origin（包括 null）、浏览器 Fetch 标头、错误 Host 和未授权的本机访问。无 CORS 授权，无任意 SQL/文件路径公共接口。

所有响应为 JSON：成功 `{"data": ...}`；失败 `{"error":{"code":"..."}}`。错误没有客户正文、SQL、密钥或堆栈。请求体最多 1 MiB，最多 24 个正在处理请求，JSON 与字段/引用/版本均校验。

| 方法 | 路径 | 作用 |
| --- | --- | --- |
| GET | `/v1/health` | 已认证健康信息 |
| GET | `/v1/version` | 服务/协议/schema |
| GET | `/v1/status` | ready/maintenance、启动时间、PID、桌面连接数 |
| GET | `/v1/customers?offset=0&limit=100` | 未删除客户列表；limit 1–500 |
| GET | `/v1/customers/{id}` | 单个未删除客户 |
| POST | `/v1/customers` | name、country、categoryId、statusId、source 创建 |
| PUT | `/v1/customers/{id}` | 完整客户 DTO；version 为期望旧版本 |
| GET | `/v1/tasks?offset=0&limit=100` | 未删除任务列表 |
| GET | `/v1/tasks/{id}` | 单个未删除任务 |
| POST | `/v1/tasks` | title、description、listId、dueDate、importance、urgency 创建 |
| PUT | `/v1/tasks/{id}` | 完整任务 DTO；version 为期望旧版本 |
| WebSocket | `/v1/events` | process-local sequence 与表名；无业务正文 |

POST/PUT 使用 `Idempotency-Key` UUID。相同命令及相同内容返回已提交结果；相同命令不同内容为 409；过期 version 为 409。业务写入、outbox 和命令回执在同一事务。字段名未知、引用无效、类型错误为 422；未认证 401；跨站等拒绝 403；不存在 404；维护中 503。

客户端先 GET 最新对象，在保留完整 DTO 的基础上修改，再 PUT。保留现有时间格式（本地日期不强制变成 UTC）、整数/枚举语义和既有 ID。客户端不得更改创建时间或用 PUT 绕过软删除确认。接口目前没有客户/任务删除命令。

示例（在原生受信任客户端中调用，不将 token 打印到终端或放进命令行）：

```dart
final client = await ServiceClient.connect(dataRoot, launch: false);
final page = await client.request('GET', '/v1/tasks?limit=100');
final created = await client.command('tasks', {'title': 'Contact customer'});
await client.command('tasks', {...created, 'description': 'Confirm delivery'}, id: created['id'] as String);
client.dispose();
```

`/internal/desktop-db`、`/internal/backup`、`/internal/stop` 属于独立 desktop 凭据。前者是固定版本的原生兼容协议，有原始数据库权限，绝不能授权给 business 身份/浏览器/AI。backup 不接受任意目录，使用已有设置；维护时须关闭所有桌面 DB 连接。stop 是正常退出，不是强杀。

事件序号只在当前进程有效，重连后应重新查询；目前没有永久事件日志、断线游标或跨设备消息系统。没有产品、复盘、AI 等空路由。
