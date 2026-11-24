# 2026-11-24 架构审查证据

- [x] 范围：当前工作区关键装配/数据/存储/同步/权限/平台链路、模块清单、隔离SQLite元数据、自动测试及第三方官方资料。不是逐行形式化验证或完整渗透/许可审计。
- [x] 当前工作区版本2.0.32+68/schema21；HEAD起点0aca504，家庭财务等历史未提交内容继续保留。Windows68/Android67是已有成品，本轮不重新打包。
- [x] [schema21.json](schema21.json)：新内存数据库提取，53张Drift表、63张总表、138个trigger、SQLite测试runtime3.53.4；不包含用户记录。
- [x] [dependencies.json](dependencies.json)：S0实施前33项直接依赖的已解析版本、本机LICENSE文件名/hash/首行。基线174个已解析包中含根包；S0仅新增本地dev包fly_service，当前175个包，无生产依赖升级。计数不表示审完传递依赖许可证。
- [x] 客户端全量基线：`flutter test --no-pub --reporter expanded`，**598通过、3跳过、20失败**，13分01秒；在任何S0原型代码加入之前执行。日志位于忽略目录`.buildlog/architecture-client-baseline.log`。
- [x] 旧Python后台：从server目录运行`.venv/Scripts/python.exe -m pytest tests -q`，**86通过，1项依赖弃用警告**，67.98秒；未连接生产PostgreSQL或SMTP。最初从根目录运行导致3个Alembic配置路径失败，改正目录后全部通过，未改后台代码。
- [x] S0新原型28项测试通过；最终与家庭财务/基础同步联合43通过，日志`.buildlog/local-service-regression.log`。全项目analyze重新执行无问题，日志`.buildlog/architecture-analyze.log`。
- [x] Windows独立AOT编译并实际运行，认证200/未认证401/浏览器Origin403/业务路径404、父stdin EOF后exit0，合成token未出现在响应/stdout/stderr，临时目录内容不变。见[机器可读证据](service_aot_verification.json)。不打开用户库，未验证macOS/iOS。

## 当前基线失败清单

| 测试文件 | 失败数 | 观察到的失败与后续工作 |
| --- | --- | --- |
| cloud_account_lifecycle_widget_test.dart | 4 | 查找已隐藏账号入口无元素；测试隔离保留表单能力/隐藏导航规则，不重新开启云入口 |
| cloud_account_widget_test.dart | 4 | 同上，旧注册导航与当前隐藏规则不一致 |
| fly_203_data_test.dart | 2 | 旧schema20预期对实际21；旧2秒轮询预期对当前5分钟兜底，需更新有效行为断言 |
| fly_204_data_test.dart | 1 | 改名测试未注入文件存储，新实体改名要求storage；应在隔离目录补齐真实夹具 |
| fly_205_mobile_test.dart | 4 | 旧保留cloud启动与目录/快捷入口断言不匹配现状；需按当前导航/同步规则细化 |
| fly_208_workspace_test.dart | 3 | 旧客户/我的/云设置界面查找失败；保留业务校验，改测当前简化流程 |
| fly_v10_tag_search_test.dart | 1 | 旧UI路径查找失败；保留全局搜索快捷键/领域搜索能力，适配已去掉一级搜索/客户标签入口 |
| polish_v8_widget_test.dart | 1 | 查找settings-category-7失败；核对当前隐藏设置与平台分类 |

- [ ] G0：逐文件确认是过期预期、夹具问题或真实回归，修复后复跑原失败及受影响流程；未完成前不得标“全客户端测试通过”。以上是日志观察，不声称每个失败都已证明无产品问题。
- [ ] G1：Flutter多DB debug警告的夹具隔离复查；当前测试多为不同executor/临时库，不能简单全局压掉警告。
- [ ] G2：后台Starlette/httpx弃用警告先锁定兼容版本与测试，再单独升级；本轮不无关改requirements。

## 后续验证与回滚

- [x] 文档检查点a0d7c61先保存，S0独立模块检查点随后保存；原有未提交文件不夹带，不推送远端。
- [x] 原型只提供认证health，回滚不涉及数据schema；源码设计不等于正式Windows/macOS后台服务已安装，现有App不会启动原型。
