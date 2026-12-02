# 当前网页诊断（Stage 6D）

点击网站连接→诊断当前网页→复制脱敏诊断。实际检查当前侧栏所在window活动tab、精确HTTPS主机和路径、Chrome contains、ISOLATED一次注入、既有握手、documentId与再次活动页/权限验证。Worker重启时通过已有页面运行时握手恢复，按版本替换自己的监听，不访问MAIN world。

输出：扩展/Service版本、主机协议与文件/工具能力、受支持域名、platform、siteGranted、state、adapterVersion、头部/消息区/编辑器布尔值。identityConfirmed始终不从页面标题推断；身份由用户确认，不能把脚本成功当账号确认。

常见状态：site_permission_required（点击授权）、site_permission_restricted（Chrome策略/站点访问限制）、page_loading（等待网页）、login_required（用户自行登录）、no_active_conversation（先打开聊天）、platform_structure_changed（用手动导入）、ambiguous_conversation（先聚焦目标输入框）、adapter_unavailable（刷新页面再检查）、stale_chat（重新确认）。Service未连接/未配对和scope_required另走原桥接提示。

诊断不含URL路径/查询、标题、手机号、账号标识、消息、Cookie、API Key或Desktop token；不导出整页DOM。自动检查只读取必要可见结构/标题，正文需用户主动选中或预览。真实平台诊断截图本轮无：按用户要求不操作Chrome。Node模拟结果不能证明真实Chrome弹窗或DOM兼容。

6d.3检查监听器是否仍有效，旧上下文异常可重建。worker注入后向指定documentId再次握手，版本/平台/页面代次不符则不可用；诊断新增handshakeReady及conversationAnchorFound，握手存在不代表账号已经确认。

## 6E 真实隔离链路发现与修复（2026-12-02）

- 原运行环境只读确认仍是6D Desktop/Service与早期chrome-m1 Host混用，早期Host没有文件/工具能力。原注册未自动修改。
- 真实隔离Chrome126 + 正式AOT Host/Service另发现系统PowerShell继承其他版本PSModulePath，CIM模块自动加载失败，自动连接安全拒绝。现改为系统PowerShell绝对位置、系统模块显式导入、仅子进程重置PSModulePath；不改变全局环境、不绕过签名或执行策略。
- Host公开诊断增加parentProof和非秘密hostDigest，不输出路径、PID、凭据或聊天；受限错误标识便于区分系统检查超时、非Chrome父进程、签名及模块失败。失败检查10秒后可由下一次显式status重试，成功检查只在该Host进程内复用。
- 隔离真实Chrome Native Messaging自动连接、预览/确认创建任务、Service确认持久化及重启后自动连接已通过；测试使用随机独立注册名，结束清理，不操作原Profile或真实账号。
- 命令行临时加载扩展的该隔离重启流程未观察到onStartup事件，启动自动打开仍保持实机未验；不把手动打开后的单页计数当自动启动成功。已改用runtime.getContexts查询扩展自己的页面去重，不新增广泛tabs权限。
