# Chrome client authorization

## Stage 6B

Existing grants keep their old meaning. Newly added `chat.messages.read`, `chat.messages.write`, `chat.capture`, `chat.analysis.read`, `chat.analysis.invoke`, `memory.read`, `memory.confirm` and sensitive `customers.followups.read` require explicit Desktop approval and default unchecked. Binding write does not authorize message storage or model charges. AI outbound also requires the Desktop's Provider/address-specific `chats`/`customers` and optional `memory` business grants. Every paid batch requires a preview and confirmation; unknown charges are not silently retried.

Desktop supports enable/status/pending/review/reject/edit scopes/revoke. Labels retain the extension ID and random browser Profile identity; no platform cookies or actual Chrome account are read. Access changes produce a new grant revision; queued/in-flight commits recheck authorization and binding. Normal webpages/content scripts cannot call this business facade.

In Fly Desktop, enable discovery for the intended workspace. Request pairing from Chrome and verify the same code in Desktop before approving. Grant customer, task, order, and library access independently.

For Stage 6A, allow **Read customers** and **Read chat-to-customer bindings** to display a bound customer. Also allow **Manually bind or unbind chats** for changes. All permissions default unchecked in the approval dialog. Desktop can edit grants and revoke the browser. The Service verifies the browser profile and scopes at each request and checks the active grant before sending business data or writing a binding.

- [x] 单独删除分析需要本地聊天管理权限，不能由analysis.read推导；删除聊天派生记忆还需memory.confirm。客户页跟进正文需新敏感scope，订单仅复用已明确授权的orders.read状态投影，不返回金额。
