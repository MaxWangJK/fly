# 2026-12-07 首页配色恢复与安装包

- 基准050037b（ui-workflow-verified-20261206），仅调整dashboard_page.dart中的首页颜色，不回退页面结构、标题栏、隐藏入口、详情/文件/备注/备份功能，也不改全局颜色表。
- 按用户截图和ui-polish-verified-20261205旧色值：首页浅色背景#F5F5F0，应收款#183B32，跟进卡#BBDCC8/前景#183B32，逾期卡#F3DFB2，其他指标卡恢复原表面及中性数字。深色模式保持深色底，恢复相同核心卡片色。
- [x] 固定SDK格式化、全项目analyze零问题（27.5秒）。
- [x] 11项既有首页与真实Flutter渲染测试通过；桌面/手机、浅色/深色共10张合成截图，见docs/ui/screenshots/dashboard-color-20261207。已目视抽查桌面首页。
- [x] Windows Release构建186.7秒，Inno安装EXE编译66.813秒；456文件载荷清单、编译器逐文件输入及Service/Host/扩展与上轮基准一致性核验通过。
- [x] Android Release构建1124.9秒；原正式签名匹配、包名com.flyproduct.fly、版本2.0.37+73和复制后SHA256一致性通过。APK CRC及三个架构最终libapp.so无.debug_段检查通过。
- [x] 本轮交付实际安装EXE及APK，没有生成ZIP，没有执行安装/修改注册/停止原后台。

交付文件：
- dist/Fly-Setup-2.0.37-build73-20261207.exe，22,296,321字节，SHA256 D6D701E9BD837BEB3C3A58652DA9EAD4B34428DF9F99D584FA0162D709FF6F26。
- dist/Fly-Android-2.0.37-build73-20261207.apk，137,888,807字节，SHA256 42A9911A663511FBA49CD86ECDABAA85795AB09297CC90F1F407637E04ED5E77。

Windows安装器未作商业代码签名（NotSigned），APK使用原正式身份。首轮安装器版本验证遇到Inno资源字符串尾部填充空格，校验器Trim后通过，未重写EXE。Android工具链输出Java/Kotlin/SDK XML兼容性警告，未升级依赖；中间ELF的DWARF警告已通过检查最终APK确认调试段不在交付库中。长构建定位到R8优化，主机当时可用物理内存约400MB，未跳过优化或关闭用户软件。

- [ ] 干净Windows10真实安装、Android/iOS/macOS真机验收；构建成功不代表已安装或真机通过。

Windows使用原installer/Fly.iss的同一AppId、用户级安装路径及MinVersion=10.0，增加可选AppSourceDir编译参数以从完整隔离载荷生成EXE；默认路径和安装行为保持不变。不创建ZIP，不执行安装，不改当前运行后台/注册。载荷复用上轮已验Service1.8.1/Host1.1.0/扩展及许可证，逐文件比较它们不变，叠加本次新桌面构建。APK使用原正式签名和com.flyproduct.fly，版本沿用2.0.37+73；本轮不旋转密钥、不打包用户数据库/凭据。

官网、书稿、扩展目录的原有调整保持；无收费API调用。交付文件和SHA256见docs/verification/dashboard_color_20261207_builds.json。回滚仅恢复首页文件到050037b并使用配套完整组件，无Schema变更，不删除用户数据。提交仅本地，不自动推送或发布。
