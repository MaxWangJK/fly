# Stage 6A 本地恢复核对

- [x] 接收HEAD4d032ee，34个6A文件未提交。核对Desktop配对、正式Service、Native Host、扩展、绑定与测试后保存原始检查点1f486e4；官网/书稿排除。
- [x] 实际已有扩展0.1.1、Service1.4.1、Protocol1、schema25、固定ID aedkbfkpaakddjnknbdaehlnlcbfkeia。本次保留源码并补全，不是EXE反编译或整目录覆盖。
- [x] 本地重新执行4项Dart专项通过：隔离1000客户分页、绑定重启持久化、配对权限、loopback签名/拒绝/重放；5项Node扩展测试通过。日志.buildlog/chrome6a_local_baseline.log。
- [x] 补充配对拒绝/发现状态；原凭据命名/manifest key/协议1保持。新Host显式协商chat能力；旧Host可继续配对和Workspace，新增聊天须用户检查后更新Host。
- [x] 用户Windows上下文只读Check确认原注册有效；未执行注册切换/删除、未清空凭据或打开生产库。
- [ ] 用户原Chrome配对全链路、WhatsApp实账号和选择器仍待验。
- [x] 云端827通过/3跳过/5失败仅是历史；本轮首轮全仓未复现Prototype/凭据/引导旧失败，文件菜单640×480等5场景专项通过；本轮最终完整结果见6B报告。

已有源码在工作区，无额外云端Patch。新增聊天仓储/工作流与受控门面；旧app_settings绑定格式保持。详细新增文件以Git差异和6B报告为准。
