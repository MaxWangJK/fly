# Fly Trusted Client（6E，实现与验证分级）

## 启用与身份

Desktop“Chrome 浏览器助手→允许自动连接”需要明确确认，可选择迁移已有固定ID的手动授权。Desktop只对自己完整安装目录中native-host/bin/fly_chrome_host.exe计算SHA256，拒绝目录外链接；摘要及启用/撤销策略放当前数据目录命名空间的OS Vault，不在Chrome或业务备份中保存。

Service1.8.0发现文件声明browserTrustedClient=1。Host1.1.0验证调用origin，固定allowed_origins沿用原ID；第一次服务调用计算自己的exe摘要，核对父进程为有效Google签名Chrome（允许系统cmd中间层），仅保存本进程内核验结果。当前账号不能核实父进程/签名时自动连接失败关闭，可由用户选择手动配对，不伪造成功。

每次Host→Service请求都使用既有workspace隔离OS秘密、HMAC、当前实例/nonce/时间窗和操作/完整数据签名；文件/聊天/工具/业务正文仍AES-GCM。host元数据与sealed包共同签名，受信授权的每次业务请求都复验当前启用策略/配套摘要/扩展/父进程核验结果。仅端口可访问、仅固定ID、仅ping成功均不够自动授权。

这不是硬件远程证明。能够读取当前OS用户Vault或篡改受信程序的本机恶意程序仍可破坏这一用户边界；不宣称可以抵御已被完全控制的Windows账号。Chrome必须真正执行allowed_origins和扩展页/Worker来源检查；内容脚本无业务RPC代理权限。

## 授权预设与退出

trusted_browser_workspace为版本化固定白名单，不直接跟随browserScopes全集变化。版本1保持原29项；本轮尚未发布的版本2增加workspace.preferences.read/write、workspace.business.read、customers.update、tasks.update，供新启用/明确迁移使用，旧版本1不会静默扩权。新业务接口仍按对象域分别检查权限及确认，不开放任意Desktop方法。保留逐接口scope、对象/绑定版本、事务、确认与幂等。可读客户/跟进/订单状态/任务/文件/聊天/Memory和用户主动Quick/聊天AI；API Key、Desktop token、SQL、Shell、任意路径/URL、家庭财务不在范围。媒体模型/媒体导入/截图写入仍独立授权，不自动继承新增高风险能力。

授权预设不代表付费许可：仍需原Provider/地址/数据范围、用户触发、模型、预算、预览、费用确认；打开工作台/连接/读取业务不会调用模型。

授予预设以mode/presetVersion及空的旧兼容scopes数组紧凑保存，读取时按启用策略展开固定白名单；避免八个Profile重复全部scope超出Windows通用凭据大小。真实Windows Vault容量/读回测试使用独立随机命名空间，结束清理三个精确key，不操作用户凭据。

主开关关闭先关闭策略、移除自动授权并通知文件/媒体/截图撤权处理；原手动授权由高级设置单独管理。逐客户端撤销留下有界OS Vault tombstone，重启或重新开启主开关不会自动恢复，必须点击明确恢复。高级scope编辑将客户端改回手动模式，自动连接不重新补齐其权限。

不同数据目录不共用策略/凭据；不同Chrome Profile使用不同随机身份与偏好，但在同一设备用户明确允许的工作空间内可访问正常业务。不是多租户账号隔离产品。Service本机loopback/Origin拒绝保持。

## 兼容与验收

新Host仅在Service声明browserTrustedClient=1时发送安装元数据，兼容Service1.7的旧手动连接。旧Host没有安装校验，不能获得自动可信授权。原Profile/扩展ID和已有手动授权不被清除。

回滚前应在新版Desktop关闭自动连接；旧版本不理解预设授权，不应编辑/复用新可信授权。保留原Profile后可按旧版本流程重新手动确认授权，业务数据库不降级/不删除。完整升级脚本保存旧注册路径，不清Vault、Profile或原配对。

隔离真实Chrome126→签名父进程检查→AOT Host→正式Service自动连接、任务确认后实际持久化、同一隔离Profile重开后重连已通过；证据见verification/chrome6e_native_browser.json，不以手工签名或内存Vault冒充。原用户Profile及真实平台账号仍待用户验收。最终工件与完整结果见P1_STAGE_06E_REPORT.md。

依据：[Chrome Native Messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)。

## 6E 订单权限预设 V3（2026-12-02）

- V1、V2白名单冻结；V3加入orders.create、orders.update、orders.financial.read。新启用/桌面明确确认迁移后才授予；旧V2不会因软件升级或新Profile连接静默取得新权益。
- 订单写入限PI号/既有客户/六状态的新建，以及状态/交期更新；统一预览、对象版本、关联客户版本、事务和幂等，不允许改金额、付款或工厂成本。
- 业务订单财务使用原OrderFinancialSummary，缺汇率返回未知，成本未录入明确提示；与家庭财务完全隔离。已有用户可在Desktop点击“更新后重新验证配套浏览器组件”并确认迁移。
