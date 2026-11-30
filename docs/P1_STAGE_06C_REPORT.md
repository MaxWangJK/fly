# Fly Chrome Stage 6C 实施报告

日期：2026-11-30至2026-12-01。基准c888aca / chrome6c-baseline-20261130；最终源码检查点f07a439。已完成本机可用环境内的6C核心实现、真实文件矩阵及完整Windows包核验；下列明确列出未开发/未验证项，不等于真实平台或所有系统验收。官网web/src/site.php及独立书稿保留，原安装/注册/Profile/凭据/用户后台不更改，不推送或部署。

## 版本及数据

- [x] 接收版本Desktop2.0.34+70 / Extension0.2.0 / Service1.5.0 / Protocol1 / Schema26。
- [x] 当前Service源码1.6.0增加browser.files.v1与browserFiles能力，Protocol1、固定扩展ID及Host不变。收藏/最近复用app_settings，无新表，无Schema迁移；保留6B七表/双检查点、AI Job及Memory。
- [x] 最终Desktop2.0.35+71 / Extension0.3.0 / Service1.6.0，完整Windows开发包437文件及ZIP核验，正式Flutter Windows Release构建254.8秒通过；源码f07a439，Schema26/Protocol1不变。

## 最终自动化结果（M7）

- [x] 全仓完整执行33分05秒：883通过、3个需独立同步后端的既有测试跳过、1失败。失败为桌面原生测试默认仍指向2026-11-28的旧`build/fly_service`镜像，导致新客户端无法启动，清理时旧测试进程仍占用临时目录；不是一次全量全绿。
- [x] 原生测试默认改为正式组装的Release配套Service，保留显式`FLY_SERVICE_TEST_BINARY`覆盖；没有删断言或放宽业务要求。清理经路径/唯一临时根双重核对的本轮测试PID12588，未停止用户原后台。该项与文件模块完整复验12项/69秒通过，包含旧数据/客户任务写入/备份重开和新增极长文件名/Unicode测试；共885个不同用例闭环覆盖，不把重复专项相加为新全量数量。
- [x] 最终固定SDK `dart analyze`零问题；Node14项/零失败。完整业务备份恢复已在本轮实际执行，原Schema迁移/AI/Memory/绑定/增量及业务回归包含在完整套件中。
- [x] 最终Chrome合成UI重验：FilePicker27、Quick21、Actions21、Media15、原Copilot18，共102张；实际扩展0.3.0固定ID加载及两种原生浏览器缩放另3张，Desktop权限截图另1张，共106张。合成RPC、实际浏览器加载、实际AOT链路和真实账号不混淆；真实平台/Provider未验。
- [x] Chrome原产品`downloadBlob`真实Downloads API：100KiB、1MiB、20MiB落盘及独立SHA256通过。headless自动接受保存，测试首轮临时文件定位失败修正后通过；未验证物理保存对话框或注册Chrome→Service全链路。隔离Chrome整棵进程树基线456110080字节、采样峰值519176192字节，包含浏览器/渲染/工具进程及合成字节准备，不能当扩展独占RSS或256MiB流式内存。
- [x] AOT后台Subsystem2，重复实例拒绝、关客户端后复用、异常恢复、持久任务/画像保留与正常停止通过；本轮并行负载冷启7573ms、恢复2253ms、working set28090368字节、空闲11.345秒CPU增量0%。不是无负载启动或容量保证。
- [x] 最终AOT Host十项诊断通过，含旧schema/缺文件及工具能力、缺凭据/旧发现、错误扩展、截断/超限消息与多帧关联。没有修改HKCU注册、原Profile及真实账号。

日志保存在忽略的`.buildlog/chrome6c_m7_*`，可迁移的结果摘要和实测数据在`docs/verification/chrome6c_*`。本轮普通自动化与真实收费Provider严格分开，真实模型调用0。

## M0 / M1

- [x] 读取完整6C要求，核对文件/存储/原生通道/权限及AI和业务边界，保存本地基准；原Node8项重新通过。
- [x] 正式文件门面、真实关联/目录/名字与标签搜索、有界元数据；独立权限在Desktop默认不选，files.list不授予正文。收藏/最近按principal隔离，已下载不冒充已发送。
- [x] 16KiB原始分块/64KiB原生帧、SHA256、异步快照、有界会话/256MiB上限、磁盘余量、暂停/恢复/取消/过期/授权撤销/源文件变化及重启清理。安全边界详见chrome/FILE_BRIDGE.md和FILE_TRANSFER.md。
- [x] 复用Desktop真实PNG缩略图缓存，限制体积/宽高/更新时间；没有缓存时显示不可用。没有独立后台图像解码器，不能把图标称为PDF/视频预览。
- [x] 浏览器接收端有界内存/写入接口与流式摘要，不把大量Base64存Worker；独立算法对平台SHA256边界及真实分块/损坏/切会话测试通过。
- [x] Dart首批联合29项通过（2分46秒）；最终文件模块10项/25秒通过，含Windows真实junction逃逸；原聊天100条/失败水位/撤权/删除回归保持。Node新增3项通过。
- [x] M1全项目静态检查零问题（36.4秒），本地模块检查点保存；原生二进制、Chrome接收和完整大文件性能留后续真实验证。

首轮测试的导入isNull冲突及app_settings缺少原updated_at字段已修正；一次联合命令列出不存在的browser_workspace_test.dart，未计为通过。正确存在的文件/配对/聊天/授权界面联合29项重新通过，未删旧测试或放宽安全断言。

## 后续待验收

- [x] M2共享File Picker及Workspace/Copilot集成，12项Node通过，三组27张合成传输Chrome真实渲染/交互通过，零溢出/脚本错误；源缩略图为明确的合成样例，未将Mock下载称为实际落盘或Native验收。目录/筛选/多选/确认/失败/换客户及文件名后缀验证，详见chrome/FILE_PICKER_DESIGN.md。
- [x] M3下载前核对客户/实际聊天标题与人工账号确认、会话变化取消、原草稿编辑/复制及手动附件降级完善，27张Chrome夹具再验通过。直接附件注入/编辑器填入仍关闭且未实机实现；无真实账号时不伪造其可用状态，详见PLATFORM_COMPATIBILITY。
- [x] M4独立Quick AI/Composer/术语及话术：复用原Provider/路由/Job/Usage/预算，独立权限与quick元数据，不推进聊天检查点/写Memory；来源删除擦除派生结果，数字/币种核对提示、用户编辑保护、右键选中文字及离线话术CRUD/变量预览。8项后端21秒，原聊天/AI/授权界面联合48项123秒，Node13项，全项目analyze35.4秒零问题，3组21张真实Chrome渲染合成服务截图通过。见chrome/QUICK_TRANSLATE.md、QUICK_PHRASES.md。真实Provider调用0。
- [x] M5受控客户/任务快捷行动、需求及网页Quick Capture：固定操作、独立默认关闭权限、明确预览/5分钟令牌、客户绑定/版本/来源/授权复验，原Service/Repository同事务与持久幂等。完成沟通/未来日期/任务各自选择，不改Stage5桌面Action Center边界；网页主动选择、公开信息、人工重复候选，新建或仅加来源备注，不自动合并。7项后端18秒、原Service/Stage5联合33项26秒、Node14项、analyze38秒零问题；新行动21张、完整Copilot18张合成服务Chrome截图通过。初次收集目标选择器可访问名称不稳定，明确aria-label后重验通过；非真实平台账号验收。
- [x] M6独立手动图片/音频：原AiCore/附件/路由/Job/Usage/预算、真实能力筛选、默认关闭的独立授权、7MiB/16KiB上传/校验/所有权/本地预览/取消/历史清理与主动转写后翻译。6项后端14秒、与Quick联合13项24秒、analyze31.2秒零问题、3组15张Chrome合成服务渲染通过。早期测试接口缺方法、误用旧表名及不存在的请求字段已修正，未通过运行不计验收。
- [ ] M6网页/区域截图保存至客户附件未实现；真实Provider媒体质量/账单未验证，0次真实调用，平台自动媒体下载关闭。按原文P1条件性范围如实保留，不能以其阻塞P0。
- [x] M7可用环境内全仓回归闭环、静态/Native/实际Chrome加载与分级截图、真正备份恢复、最终二进制尺寸矩阵/资源、完整437文件Windows ZIP及文档/本地检查点完成。首轮失败与专项复验分开，未验证平台不勾选。
- [ ] 真实WhatsApp、用户原配对链路、真实Provider/账单、macOS按实际环境记录；无用户通过AI设置配置并明确预算时不调用模型。

## 回滚与停止边界

- [x] 可回滚到c888aca的Schema26完整代码及原6B包；本阶段暂未改Schema，新增设置保留不会阻止旧库读取。回滚前仍需保存工作/备份并停自己的测试服务，不能杀用户当前生产后台。
- [x] 新Host需用户先Check、必要时明确ReplaceExisting，保留旧清单和扩展Profile，不卸载/重置浏览器。
- [x] 结束停在6C，不进入6D/6E、支付、手机或跨网同步，不自动发送。

## 接口与实现核对

- [x] `POST /v1/browser/files`：固定`{view,payload}`门面，包括目录/列表/详情/真实缓存缩略图/收藏/最近，以及transfer_create/status/read/pause/resume/cancel/complete；`POST /v1/browser/tools`复用同一认证加密通道，承载固定Quick/Phrases/Actions/Media操作。Native仍是Protocol1，新增能力协商；没有任意表、SQL或路径接口。详见[LOCAL_API](LOCAL_API.md)。
- [x] Desktop新增权限逐项可见且默认不选：文件元数据/客户文件/预览/传输/最近/收藏，Quick读取/调用/术语，话术读写，客户新建/备注/跟进/任务，以及媒体读取/调用/附件。旧files.list、分析和Memory授权不会隐式扩大到新功能。
- [x] 原文件索引及客户/订单/财务附件关联为唯一来源；原`app_settings`保存收藏、最近和话术，原`ai_jobs.options_json`保存quick/media领域及来源，原`service_commands`保留业务/导入回执。没有新依赖、新业务表或Schema迁移，家庭财务不进入浏览器工具。
- [x] 翻译/润色/Composer默认只处理当前主动输入；可选客户背景/已存来源/已确认记忆及术语需额外授权。固定Schema、数字/币种复核、完整请求预览、实际模型/未知费用提示、一次明确确认、持久幂等/缓存、取消与用户编辑保护；失败不自动重试付费调用。Quick不推进原聊天Capture/Analysis检查点。
- [x] 话术本机可离线维护，变量只来自显式真实输入，未知变量/缺值不伪造；网页只取用户主动发起的标题/净化URL/选中文字，人工编辑并检查候选，不能扫描联系人/内部Store/整页历史。
- [x] 人工业务行动经原业务服务/Repository同事务执行；独立完成沟通、未来日期和任务，不把排期冒充已完成。日期单独变更保留原下一步说明；来源/绑定/对象版本/撤权重验、回执幂等，失败整体回滚。Stage5 AI Action Center原可信桌面确认边界保持，不授予模型执行权限。
- [x] 文件传输接受安全根下普通文件的原始字节，图片/PDF/视频都可下载，零字节也有完整协议；并不包含PDF/视频内容渲染器或格式转换。图片预览只复用符合大小/尺寸/时效限制的真实PNG缓存，没有缓存就明确不可用。媒体识别独立限制PNG/JPEG/GIF/WebP、PCM WAV/MP3、7MiB和5分钟，不表示任意编解码格式可用。

## M7发现的问题与修正

- [x] 连续Native分块触发旧512 nonce容量：保留有效时间窗防重放，容量提高为有界8192，达到上限返回429繁忙；Host/Worker识别busy，文件最多3次传输重试，不关联模型重试。8192/重放/容量/过期恢复均有测试。
- [x] 只改跟进日期可能清空原下一步说明：空白或省略时保留既有内容，显式非空才替换，补回归。
- [x] 极长文件名截断会丢后缀：有界首尾省略且保留扩展名，避免截断UTF-16代理对，补中文/emoji边界测试。
- [x] Windows生成镜像短时共享冲突造成EDITBIN临时改名失败：仅对经过PE校验的自编译未签名产物原地设置两字节Subsystem，有限重试并再次校验；不改安装文件、不停用户进程、不关闭系统防护。实际最终后台生命周期验证Subsystem=2。
- [x] 自动截图在Chrome原生缩放后全页捕获再次调整视口而裁剪，改为实际视口截图并核对全部可见控件边界。下载测试首轮按建议名称找临时文件失败，改从浏览器返回的实际下载保存后独立校验；没有修改产品下载行为来迎合测试。
- [x] 最终静态首轮发现测试工具4项提示（空断言/空感知/两处循环括号），只修测试工具；结果以最终复验记录为准。完整业务备份首轮在独占连接仍开时检查失败，改在开启恢复服务前检查，再真实读取恢复后的业务/文件/媒体/话术/收藏/回执，OS凭据和缓存不入备份。

## 主要代码与证据

| 范围 | 主要文件 |
| --- | --- |
| 服务端文件与安全 | `lib/core/local_service/browser_file_service.dart`、`browser_bridge.dart`、`local_business_server.dart` |
| 受控快捷业务 | `browser_tools.dart`、`browser_quick_ai.dart`、`browser_phrases.dart`、`browser_actions.dart`、`browser_media.dart`、`business_service.dart` |
| 原AI复用 | `lib/core/ai/ai_core.dart`及原Provider/附件/Job/Usage/Memory服务 |
| 桥接与扩展 | `bin/fly_chrome_host.dart`、`extensions/fly-chrome/background.js`及file/quick/actions/media模块、Workspace/Copilot入口 |
| 自动化 | `test/browser_*_test.dart`、`test/chrome6c_backup_test.dart`、扩展Node测试、`tool/chrome_*`原生/Chrome工具 |
| 构建 | `scripts/build_chrome_6c_windows.ps1`、`scripts/build_local_service.ps1`、`tool/verify_chrome_windows_package.py` |

原生性能证据和Chrome合成UI证据分别存`docs/verification/chrome6c_*`；截图在`docs/chrome/screenshots-6c/`。UI中的模型/业务RPC夹具明确为合成，不能证明真实账号、Provider或平台附件已验收。最终完整包的`BUILD_INFO.json`记录源码，`VERSION_MANIFEST.json`记录组件契约，`FILES.sha256.txt`逐文件核验。

## 未完成与未验证边界

- [ ] 网页/区域截图保存至客户附件未开发，属于原要求条件性P1增强；没有以空实现标完成。
- [ ] WhatsApp真实账号/DOM/账号切换、原用户Chrome配对全链路、直接附件注入及编辑器填入未验，注入关闭。支持用户下载/复制后原生添加并手动发送，不代表平台附件大小验收。
- [ ] 真实Provider文字/媒体语义质量、限流和账单未验，真实调用0；须用户在原Desktop AI设置亲自配置OS凭据并明确预算后再验。
- [ ] Chrome大文件File System Access真实保存选择器及256MiB浏览器进程峰值未验；原生支持不等于浏览器/聊天平台支持。小文件headless实际下载与完整原生链路分开报告。
- [ ] macOS Native Host尚未实现/验证，干净Win10安装、原生DPI/读屏、真实网络与账号端到端、Android/iOS不在本轮验收。
- [ ] 单个Service重启后的旧transferId不续传，需重新选择；Host重启可恢复同一活跃会话。大文件受64KiB安全帧限制，不能据本机合成文件吞吐宣称高速或多用户容量。

没有变更用户生产业务目录、原后台PID、Native注册、Chrome Profile和OS凭据。安装与回滚按[INSTALLATION](chrome/INSTALLATION.md)，本阶段代码无新Schema，旧25程序仍不能盲开26库。新目录完整携带配套Service/Host/SQLite原生库与许可证；不要只运行孤立exe或反复重启旧helper。

## 最终AOT文件尺寸矩阵

实际路径：最终AOT Native Host → 认证/加密loopback → 最终AOT Service/原索引/SQLite → 有界私有快照 → Native分帧 → 测试接收器流式真实落盘 → 独立整体SHA256。此接收器不是Chrome保存选择器，也不是WhatsApp附件。固定16KiB原始分块/64KiB帧，计时包含准备/传输/最终校验。测试与全仓回归、Chrome检查及后续构建存在并行负载，不能视为无负载基准、网络容量或平台附件上限。

| 尺寸（1024进制） | 总耗时（秒） | MiB/s | 校验/落盘 |
| --- | ---: | ---: | --- |
| 100KiB | 1.325 | 0.074 | 通过 |
| 1MiB | 4.244 | 0.236 | 通过 |
| 5MiB | 15.985 | 0.313 | 通过 |
| 20MiB | 60.227 | 0.332 | 通过 |
| 50MiB | 263.572 | 0.190 | 通过 |
| 100MiB | 375.301 | 0.266 | 通过 |
| 256MiB | 650.285 | 0.394 | 通过 |

- [x] 最终二进制摘要与报告绑定，Service `19e1e7b2ed82065f704ed074f841ce607079f9574e40d21adfe164415dbf52a1`；Host `5fef9b382a0aea62c21dc95fadf45d367eaa575324d56ac6689769e2cda3abe0`。最终包必须与此匹配。5MiB实际暂停/恢复及Host重启继续同一会话；取消保留原文件、撤权拒绝、最终残留快照0，stderr无正文/错误。
- [x] 27856个Native响应，最大22119字节；采样Service峰值57597952字节（54.9MiB）、Host峰值42885120字节（40.9MiB），不会随256MiB整文件放入进程。256MiB传输期间Host CPU累计163.109秒、Service230.594秒，不等于瞬时CPU百分比。
- [x] 原生矩阵冷启3195ms，空闲14.422秒两进程CPU增量均0%。独立生命周期测量冷启7573ms，反映并行负载差异；不挑最优值代替实际状态。
- [x] 对本轮所有权标记快照目录进行2秒采样353次（从100MiB阶段开始），观察到单快照峰值268435456字节；这是私有缓存分量，不包含原文件、浏览器目标副本和全部测试磁盘空间。完整矩阵结束临时根与本轮测试凭据已清理，原用户后台未停止。
- [ ] 性能后续仍可优化；当前串行小帧安全通道在本机并行负载下只有约0.19–0.39MiB/s的大文件吞吐。不能为追求速度去掉来源/授权/绑定/摘要复验，也不在本轮引入跨网服务或复杂队列。

## Windows交付与最终停止

- [x] 正式构建源码`f07a439`，Desktop **2.0.35+71** / Extension **0.3.0** / Service **1.6.0** / Schema **26** / Native **Protocol1**。没有新增依赖，原SQLite/Dart及依赖许可证随包；本轮扩展新增activeTab/contextMenus等受控能力，不用all_urls或后台页面扫描。
- [x] 完整目录：`E:\workSpace\fly\build\chrome-6c\Windows-Dev\`，启动`fly.exe`。依赖全部随目录移动，包含Service、Host、27个扩展根文件、SQLite库、data与许可证；不是单文件EXE、签名安装器或干净Win10安装声明。
- [x] ZIP：`E:\workSpace\fly\build\chrome-6c\Fly-Chrome-6C-Windows-x64-2.0.35-build71.zip`，35640820字节；SHA256 `1A0A33486C454FC82D24B7A310CA2A5E1E8CCF631FDD9028CA0003DC974196F2`。437个目录文件及437个ZIP文件全部摘要核验，4个原生工件、27个扩展文件与本次构建一致，最终Native矩阵Service/Host摘要与包内再比对通过。
- [x] 包不含业务库/私有签名密钥/用户Profile/API Key；本轮69个变更文本文件的密钥特征检查未发现匹配。原官网、书稿保留未提交，原后台PID14516和注册/Profile未操作。
- [x] 本阶段Windows GUI未实际启动，避免影响用户既有目录/后台；Desktop真实组件/Repository/Service的端到端启动、写入、备份及重开在隔离Widget+原生服务测试通过。不能将其冒充真实桌面前台或干净Win10验收。
- [x] 升级、权限、手动附件和回滚步骤见`chrome/INSTALLATION.md`；用户先保存工作并从旧设置停止旧Service，完整新目录先用隔离目录验证，Host先Check，仅在用户明确选择后Install/ReplaceExisting。不要由后续代理擅自重置配对或替换原安装。
- [x] M1至M6本地检查点`c00f034 / 037afa0 / a9b6d2b / e4b64aa / 707367f / 1543699`，最终源码`f07a439`，验收本地标签`chrome6c-verified-20261201`。Schema26无6C迁移，可回到6B基准c888aca完整包；更早25库需对应升级前快照，不能盲开26。
- [x] 停止在6C，不进入6D/6E，不推送、发布、部署、注册用户或自动发送；条件性截图及真实平台/Provider/macOS项目继续保持未完成/未验证。证据日期部分按UTC为11月30日，报告按本地跨午夜为12月1日。
