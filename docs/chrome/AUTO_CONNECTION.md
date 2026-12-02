# 自动连接与恢复（6E）

- Desktop明确启用可信客户端后，固定Fly扩展经Native Host读取既有当前workspace发现文件及当前端口；不扫描端口，不向网页暴露密钥。
- 原Service重启/端口改变时，Host每次重新读取发现信息并使用新实例签名；凭据、绑定、scope和单写入者保持。
- 扩展可见页面已连接时30秒状态检测；失败按2/5/15/30/60秒有限退避，六次失败停止，用户点击重新检测可再试。未授权/撤销/身份失败/版本不兼容不循环启动Host；隐藏页面不唤醒，业务写入不自动重发。
- 用户界面仅显示连接、未连接和需要处理；高级诊断仍区分Host未注册、Service停止、协议/能力、权限及数据错误。
- 不自动启动未知exe或停止旧后台；Service未运行提示打开Fly。系统登录启动仍沿用现有用户级设置。

统一升级入口scripts/Upgrade-Fly-Browser.cmd（最终随完整包复制至根目录），内部脚本默认只读Check；Upgrade需要显式确认且先关闭Chrome。完整包摘要逐项验证后，Host装入用户级稳定的版本化摘要目录并切换当前用户注册，原Service/Profile/Vault不改。失败恢复旧注册；Rollback拒绝覆盖之后被别的安装改动的注册。

- [x] 旧正式443文件包WhatIf预演通过，无注册/文件变更。
- [x] 隔离真实Chrome/Native/Service自动连接、任务预览确认后持久化、同一隔离Profile重开后连接通过；见verification/chrome6e_native_browser.json。原用户注册/Profile未动。
- [ ] 统一升级脚本实际安装/失败回滚、原用户Profile端到端仍未验，不以预演或随机测试注册代替正式升级验收。
