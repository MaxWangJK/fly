# Quick Translate 与 Smart Composer

- [x] Workspace 的 Tools、Copilot 回复页、Chrome 选中文字右键入口。只在扩展可信页面预览并确认后调用；可编辑文本框的网页右键入口禁用，用户可主动粘贴。
- [x] 自动源语言、双语对照、目标语言及自定义语言、自然/商务/简短/坚定等语气；不将语言可选项冒充某个模型已实测支持。
- [x] 复用原 AiCore Provider、OS 凭据、模型能力、routes.translation / writing_polish / business_reply、Job、Usage、取消及预算；无第二套密钥或模型调度。
- [x] 独立权限 ai.quick.read / ai.quick.invoke；旧聊天分析权限不继承。术语需 ai.terms.read 与 Provider memory 授权，用户最多选择10项当前有效企业术语。
- [x] 默认只发送主动输入、语言、语气和明确选定的术语；不读客户或聊天，不写 Memory，不推进任何聊天检查点。后台更新、输入按键和切客户不产生模型调用。
- [x] 可选背景需已核对绑定、对应浏览器及 Provider 许可；仅客户受控投影、最新3条已保存消息（单条≤1200字，注明截断）、明确勾选时最多5条授权确认记忆；总业务输入≤24KB。来源、权限及模型/提示词变化使预览/缓存失效。
- [x] 预览5分钟、单次明确费用确认；费用未知如实显示。固定Schema结果、保留数字/币种的本地提醒、用户人工核对条件；不能用字面检查声称语义绝对正确。
- [x] 原 ai_jobs.options_json.quick 独立命名空间，默认普通AI历史不带入，持久幂等及并行准入，安全复用有效相同结果；失败/取消不自动重试。删除来源聊天同时擦除派生 Quick 正文，费用回执保留。
- [x] 浏览器生成期间保留用户编辑，切会话取消/失效；复制/采用均由用户操作，不自动发送。
- [ ] 真实 Provider 的翻译质量、账单和语言能力未验证。本轮0次真实模型调用，不复用聊天中旧密钥。

接口：认证加密 tools 操作（Protocol1），固定 ai.models/terms/preview/start/job/history/cancel/delete。原生响应≤40KB、输入≤32KB；拒绝网页/Content Script/Popup 直接调用、任意路径与SQL。

测试：8项后端隔离测试21秒通过；13项Node协议/传输回归通过；390浅色、320深色、1100宽屏共21张Chrome实际渲染合成服务截图，变量缺失、话术编辑及AI期间编辑保留通过。它们不是付费模型或真实聊天验收。最终全量结果以阶段报告为准。

浏览器选中文字暂存于仅可信扩展可读的 storage.session，按窗口/标签/60秒消费并移除；不存业务主库或API Key。[Chrome storage](https://developer.chrome.com/docs/extensions/reference/api/storage)、[contextMenus](https://developer.chrome.com/docs/extensions/reference/api/contextMenus) 为接口来源，未新增依赖。
