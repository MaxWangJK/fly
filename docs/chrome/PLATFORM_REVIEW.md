# Fly Chrome 平台和协议审查

## Chrome

- Chrome 官方 Native Messaging 协议依赖清单的精确 `allowed_origins`、调用来源参数和原生字节序的 32 位 UTF-8 JSON 长度前缀。Fly 双向帧限制为 64 KiB，过大、截断和非法帧结束连接。[官方协议](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)
- Google 文档说明 Chrome 105 起 `connectNative()` 的连接能让扩展 worker 保持运行。Host 断开后 worker 释放未完成请求，下次操作重新连接。每个请求有超时，业务正文和请求队列只保存在内存。[官方生命周期](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle/)
- Side Panel 使用扩展包内资源，打开由用户操作触发。当前清单只申请 `nativeMessaging`、`sidePanel` 和 `storage`，无站点权限或新标签接管。[官方 Side Panel API](https://developer.chrome.com/docs/extensions/reference/api/sidePanel)
- 如果后续申请商店发布，按扩展处理的用户数据和权限提供准确披露并取得所需同意。[商店政策](https://developer.chrome.com/docs/webstore/program-policies/policies)

## 聊天来源

WhatsApp 条款限制未经授权的自动访问或收集。Meta 对 Facebook 的公开说明同样明确自动收集需要获得许可。当前构建只提供侧栏连接入口，聊天功能后续可优先使用用户选择的粘贴文本和官方导出文件。首次导入应保留来源范围，只有来源连续且检查点有效才复用增量。自动历史加载仍需核实平台允许的范围和真实测试授权。[WhatsApp 条款](https://www.whatsapp.com/legal/terms-of-service) · [WhatsApp 官方导出](https://faq.whatsapp.com/1180414079177245/) · [Meta 自动收集说明](https://about.fb.com/news/2021/04/how-we-combat-scraping/) · [Meta 官方导出](https://about.fb.com/news/2023/10/manage-your-information-across-apps/)

## 开源参考

| 项目 | 公开许可证 | 本轮用途 |
| --- | --- | --- |
| [Google Chrome Extensions Samples](https://github.com/GoogleChrome/chrome-extensions-samples) | Apache-2.0 | 核对 Windows 当前用户注册位置和消息规范。 |
| [Open Chat Archiver](https://github.com/tyhallcsu/messages-saver-open-source) | MIT | 调研滚动范围、显示时间歧义与导出格式。 |
| [Whts](https://github.com/LuizEduPP/Whts) | MIT | 调研网页内交互模式。 |
| [WhatsText](https://github.com/sdemanas/WhatsText) | MIT | 调研官方文本导出解析入口。 |
| [WPPConnect WA-JS](https://github.com/wppconnect-team/wa-js) | Apache-2.0 | 核对浏览器内适配器的能力划分。其注入式 WhatsApp Web API 没有作为本阶段依赖。 |

本轮仅参考公开文档和项目，未复制第三方代码或引入运行时依赖。Service 使用仓库已锁定的 Dart 依赖，Windows 构建继续适用原有原生库和许可证规则。
