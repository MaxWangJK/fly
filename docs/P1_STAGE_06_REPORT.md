# P1 第六阶段开发检查点

日期为 2026-11-30。起点为 `4d032ee`，上一稳定 UI 标签为 `ui2-jade-ink-verified-20261129`。

| 里程碑 | 当前状态 |
| --- | --- |
| Chrome-M0 | 已核查 Fly Service、Jade & Ink 设计及相关平台资料。Chrome 加载扩展、Side Panel 资源和 Native Host 帧协议通过分段验证。附件视频两次下载失败，文件内容传输可行性待验证。 |
| Chrome-M1 | Windows Native Host、独立配对、权限和撤销、连接状态、开发环境安装脚本已实现。Windows 注册表和凭据写入受当前环境限制，整链路验收待完成。 |
| Chrome-M2 | 已实现只读 Bento 工作台、待跟进与今日任务抽屉、客户、订单状态、任务和文件目录页面、分域查询及固定网页快捷入口。可编辑布局、Service 保存的快捷网址、财务概览和全局搜索待完成。 |
| Chrome-M3 至 M7 | 聊天绑定、采集和增量分析、AI 草稿、文件传输、平台适配和最终交付待完成。 |

## 服务和权限

- Service `1.4.0`，原 API 协议为 v1，新增特性 `browser.bridge.v1`。数据库保持 Schema 25，浏览器配对和授权写入当前系统用户的凭据库，业务备份无需包含该凭据。
- Chrome MV3 使用原生 HTML、CSS 和 JavaScript，无新增前端依赖。开发版本的公开扩展 ID 与 Native Host 清单固定。浏览器只持久化随机 Profile 标识。Desktop Token、AI Key 和工作区密钥沿用系统凭据保护。
- Native Host 通过 Windows 当前用户的注册表和 Chrome `allowed_origins` 绑定扩展。连接到 Service 仅使用回环地址、有界 RPC、服务实例绑定、消息签名及时间窗防重放。工作台请求和响应正文另用 AES-GCM 加密，复用已有 `cryptography` 依赖。
- Desktop 设置中启用工作区发现，核对 Chrome 显示的短期配对码后逐项授权。权限为 `customers.read`、`tasks.read`、`orders.read` 和 `files.list`，每次业务查询检查授权，撤销影响后续请求。文件页只包含素材库元数据。订单页只提供编号、状态、优先级和日期。
- Chrome 扩展使用桌面 UI 的 Jade & Ink 主色，提供桌面宽幅 Bento、浅深系统主题和窄屏布局。侧栏当前用于连接及配对。附带的视频暂时无法读取，视频动效对照待补。

## 当前验证

| 项目 | 结果 |
| --- | --- |
| `dart analyze` | 全项目通过，零问题。 |
| Flutter 专项回归 | 34 通过。包含浏览器权限、加密查询、工作流、记忆，以及原分支既有的备份和迁移用例。 |
| 原 Service 专项 | 另跑时 4 通过、1 失败。失败项是既有 Windows 凭据库写入测试 `credential_write_failed`。 |
| 原生可执行文件 | Windows Dart AOT 生成 Service 和 Native Host。Windows Host 独立进程通过 5 项协议校验，覆盖同批多个帧、错误扩展来源、过大帧、截断帧、未允许操作。 |
| Chrome | Chrome 126 隔离 Profile 实际加载 MV3 扩展，验证无 Host 提示、390 像素宽度无水平溢出、跟进抽屉和文件页切换、Popup 和 Side Panel 资源。 |
| Windows Chrome 整链路 | 当前执行环境拒绝创建当前用户的开发 Host 注册表项。隔离 AOT Service 启动验证也遇到系统凭据写入限制。Chrome→Host→Service 实机配对保持待验。 |
| 第三方网站和 AI | 使用合成测试库。未访问真实客户会话，收费 Provider 调用 0。 |

安装、分段联调和回滚说明见 [Windows 开发安装](chrome/INSTALLATION.md)。平台能力及来源见 [平台和协议审查](chrome/PLATFORM_REVIEW.md)。
