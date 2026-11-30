# Stage 6A 本地恢复核对

- [x] 接收HEAD4d032ee，34个6A文件未提交。核对Desktop配对、正式Service、Native Host、扩展、绑定与测试后保存原始检查点1f486e4；官网/书稿排除。
- [x] 实际已有扩展0.1.1、Service1.4.1、Protocol1、schema25、固定ID aedkbfkpaakddjnknbdaehlnlcbfkeia。本次保留源码并补全，不是EXE反编译或整目录覆盖。
- [x] 本地重新执行4项Dart专项通过：隔离1000客户分页、绑定重启持久化、配对权限、loopback签名/拒绝/重放；5项Node扩展测试通过。日志.buildlog/chrome6a_local_baseline.log。
- [x] 补充配对拒绝/发现状态；原凭据命名/manifest key/协议1保持。新Host显式协商chat能力；旧Host可继续配对和Workspace，新增聊天须用户检查后更新Host。
- [ ] 用户Windows账号/Chrome配对、WhatsApp实账号和选择器仍待验；没有删除现有注册/凭据或打开生产库。
- [ ] 云端827通过/3跳过/5失败仅是历史；本轮文件菜单640×480/Prototype/凭据/引导回归将另记。

已有源码在工作区，无额外云端Patch。新增聊天仓储/工作流与受控门面；旧app_settings绑定格式保持。详细新增文件以Git差异和6B报告为准。
