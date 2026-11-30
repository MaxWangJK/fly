# 本机快捷话术

- [x] 共享 Service 的 app_settings 键 business.phrases.v1；无新表/Schema，未来Desktop可复用同一服务。与企业术语、AI提示词和长期记忆分开，不自动进模型上下文。
- [x] 少量自然商务示例、15种分类、自定义分类、搜索/分页、收藏、排序值、新建/编辑/删除；离线无需模型调用。单库≤200条/512KB。
- [x] phrases.read / phrases.write 独立授权；修改需确认、expectedVersion、UUID回执与同事务写入，重试不重复创建。
- [x] 仅字面变量 customerName/companyName/productName/userName/userCompany/selectedBusinessInfo；无代码求值，拒绝未知/畸形变量及表达式。缺值不生成最终文本，不虚构价格/交期。
- [x] 当前真实客户名称可预填，用户仍需核对；更换会话清空未确认话术详情。变量修改使旧预览失效，最终预览后复制。明确点AI润色才进入独立Quick输入，仍需模型预览与费用确认。
- [ ] 实际平台填入仍关闭；复制、用户自行粘贴/发送可用，不声称已发送。

原生 tools 的固定视图 phrases.list/get/render/mutate。仅可信Workspace/Copilot页面。离线、持久重启、变量缺失、表达式拒绝、版本冲突、幂等与独立费用记录测试见 test/browser_quick_tools_test.dart；真实Chrome渲染证据见 docs/verification/chrome6c_quick_tools_ui.json。
