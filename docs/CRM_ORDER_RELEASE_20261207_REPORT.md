# 客户/订单改造测试安装包（2026-12-07）

## 基准与交付目标

- [x] 业务源码基准56989e6；本轮更新版本、构建/交付文档，并修复Native Host对Schema27的能力协商兼容，不重复改造业务。
- [x] Desktop/Android 2.0.38+74，Service1.8.2，Schema27；原Android包名和签名身份不变，Windows保持现有安装AppId。
- [x] 沿用上一阶段真实测试：120个不同相关用例闭环、最终analyze零问题、1项缺三设备隔离服务器跳过；业务源码SHA256与验收清单一致，不把构建当成新增业务测试。
- [x] 用户当前明确授权Windows安装EXE、APK和Git提交，不推送、不自动安装、不操作正式数据库/原后台/浏览器Profile/官网或书稿改动。

## 构建与核验（完成后逐项记录）

- [x] 项目固定SDK重新编译Service1.8.2，复制SQLite原生依赖及许可证；Windows用户后台PE子系统为无控制台窗口形式。
- [x] Windows Release构建157.8秒，完整安装器源载荷456文件，后台/Host/扩展及源文件SHA256核验通过。
- [x] 最终载荷Service隔离冷启动/重新连接/单实例/异常恢复/数据持久化/主动停止全部通过；Schema27 / Service1.8.2，PE子系统2。
- [x] 原生实测冷启动1611ms、恢复2238ms、工作集29,110,272字节、私有内存23,789,568字节，10,325ms空闲采样CPU单核0.0%；测试仅为本机合成数据，不代表所有设备。
- [x] Android Release构建904.1秒；原签名、包名com.flyproduct.fly、版本2.0.38+74、最终APK CRC及三个架构ELF无调试段检查通过。
- [x] 安装EXE/APK SHA256、完整456文件载荷清单及安装器逐文件编译记录通过，详见verification/crm_orders_release_20261207_builds.json。
- [x] 最终analyze零问题；Host真实隔离进程/loopback/SQLite协商、100条聊天持久化、幂等回执和撤权拒绝通过，无真实浏览器注册或账号读取。
- [ ] 干净Win10安装、Android真机及Apple平台未验证，不自动执行安装。

## 用户升级

安装前保存草稿、关闭桌面，并在原软件设置中主动停止旧后台；不要只替换fly.exe。保留完整业务数据备份。首次新后台打开26库会先生成SQLite一致快照，再升级到27。新库不能由旧版直接打开；回滚需要停止新后台、恢复升级前完整备份，再换回完整旧应用。

## 打包机制

- scripts/build_crm_orders_release.ps1：固定SDK、独立新Service、桌面、安装器与原签名APK。
- tool/package_crm_orders_release.py：重新构建兼容Host并保留已验证扩展，排除旧Service后装入本次新后台；更新版本及升级说明，不包含业务库/凭据。
- scripts/verify_crm_orders_release.ps1、tool/verify_crm_orders_apk.py：源码哈希、构建时序、载荷文件、安装器编译、APK签名/包名/版本/CRC/最终ELF核验。

保留旧安装包作为回滚工件，Windows交付为安装EXE，不生成ZIP。本轮无模型调用。

## 本地交付文件

- Windows安装器：dist/Fly-Setup-2.0.38-build74-20261207.exe。
- 原签名Android：dist/Fly-Android-2.0.38-build74-20261207.apk。
- Windows安装器未签Authenticode，未执行安装；Android沿用原证书。所有原生真机/干净安装未验事项仍保持未完成。

## Host兼容修复与回滚

bin/fly_chrome_host.dart原有聊天能力检查只接受Schema26，更新为接受26或27。Host仍为1.1.0/Protocol1，载荷标记nativeHostRevision=schema26-27-compatible并记录独立源码及二进制哈希；不改变权限、扩展ID或注册。扩展沿用上一已验证0.5.1载荷。此修复经实际独立Host进程而非Mock验证。

代码基准56989e6及标签crm-orders-source-verified-20261207保留；本轮完成后建立crm-orders-release-verified-20261207本地标签。代码回退不等于数据库降级，业务库按前述完整备份恢复。未提交安装包、构建缓存、用户数据及无关官网/扩展/书稿改动；未推送。
