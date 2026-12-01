# 当前网页诊断（Stage 6D）

点击网站连接→诊断当前网页→复制脱敏诊断。实际检查当前侧栏所在window活动tab、精确HTTPS主机和路径、Chrome contains、ISOLATED一次注入、既有握手、documentId与再次活动页/权限验证。Worker重启时通过已有页面运行时握手恢复，按版本替换自己的监听，不访问MAIN world。

输出：扩展/Service版本、主机协议与文件/工具能力、受支持域名、platform、siteGranted、state、adapterVersion、头部/消息区/编辑器布尔值。identityConfirmed始终不从页面标题推断；身份由用户确认，不能把脚本成功当账号确认。

常见状态：site_permission_required（点击授权）、site_permission_restricted（Chrome策略/站点访问限制）、page_loading（等待网页）、login_required（用户自行登录）、no_active_conversation（先打开聊天）、platform_structure_changed（用手动导入）、ambiguous_conversation（先聚焦目标输入框）、adapter_unavailable（刷新页面再检查）、stale_chat（重新确认）。Service未连接/未配对和scope_required另走原桥接提示。

诊断不含URL路径/查询、标题、手机号、账号标识、消息、Cookie、API Key或Desktop token；不导出整页DOM。自动检查只读取必要可见结构/标题，正文需用户主动选中或预览。真实平台诊断截图本轮无：按用户要求不操作Chrome。Node模拟结果不能证明真实Chrome弹窗或DOM兼容。

6d.3检查监听器是否仍有效，旧上下文异常可重建。worker注入后向指定documentId再次握手，版本/平台/页面代次不符则不可用；诊断新增handshakeReady及conversationAnchorFound，握手存在不代表账号已经确认。
