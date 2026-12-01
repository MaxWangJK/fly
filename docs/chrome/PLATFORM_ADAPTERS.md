# Stage 6D 统一运行时

platform-registry.js定义精确HTTPS站点和Business路径；platform-runtime.js为可序列化ISOLATED函数，内部按平台选限定聊天区域，返回版本/页面代次/能力/状态。site-permissions.js只在可信页面请求权限。sidepanel负责人工身份、绑定、主动采集，copilot-business复用历史/Memory/Job，其他工具共用原模块。不为形式新建大量空类。

能力声明：selectedText/renderedMessages/manualImport候选实现；accountIdentification=false、automaticHistory=false、insertDraft=false、prepareAttachment=false、liveVerified=false。元数据检查不读正文；rendered模式限制100条与23KB，选择模式仅当前聊天范围并排除编辑器。多聊天先聚焦，标题复用时令牌旋转，SPA/刷新/撤权使原上下文失效。

6d.3令牌同时比较公开DOM线程/消息元数据、编辑器及区域对象，不能仅复用同名标题。缺少可用锚点时拒绝自动识别，转人工导入；元数据不返回worker，必要虚拟列表变化会要求重新确认。

Node合成DOM覆盖标题节点复用、范围限制、已渲染读取、Meta多候选和聚焦、Business路径；实际网页未验。分别参阅WHATSAPP/MESSENGER/FACEBOOK_COMPATIBILITY及CROSS_PLATFORM_MEMORY。以下为历史版本：

# WhatsApp Web adapter

Click the extension toolbar icon on `https://web.whatsapp.com/` to grant temporary tab access, then open the Side Panel. The first pass inspects the visible chat heading. It treats the name and DOM node as a transient display context. Two phone numbers with international codes must be verified manually before revealing or modifying a saved binding. Review the numbers again when chat context changes or the panel is reopened. Group bindings are outside this stage.

For preview, select text visibly inside the current chat and click **Preview selected page text**, or paste text directly and click **Preview pasted text**. Select which lines to include. Sender direction and time are marked unverified when the source is plain text. **Clear** removes the draft; a chat switch also clears it. The optional removable Fly shortcut is inserted by user action only if the chat header is present.

Actual WhatsApp rendering, account-switch behavior, and selector compatibility must be tested on an authorized account. For the platform policy sources, see [Platform review](PLATFORM_REVIEW.md).

运行时还检查当前API是否持有旧监听器，旧上下文dispose报错可安全重建；worker在注入后必须向指定documentId再次握手，版本/平台/页面代次均相同才报告可用。合成测试不替代Chrome原生重载验证。
