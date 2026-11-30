# Fly Chrome Stage 6C 实施报告

日期：2026-11-30。当前为开发中记录，不是最终全阶段验收。基准c888aca / chrome6c-baseline-20261130；官网web/src/site.php及独立书稿保留，原安装/注册/Profile/凭据/用户后台不更改，不推送或部署。

## 版本及数据

- [x] 接收版本Desktop2.0.34+70 / Extension0.2.0 / Service1.5.0 / Protocol1 / Schema26。
- [x] 当前Service源码1.6.0增加browser.files.v1与browserFiles能力，Protocol1、固定扩展ID及Host不变。收藏/最近复用app_settings，无新表，无Schema迁移；保留6B七表/双检查点、AI Job及Memory。
- [ ] 最终Desktop/Extension版本及完整Windows构建清单在M7填写；当前不能把6B旧包当6C交付。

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
- [ ] M7文件尺寸矩阵/真实性能、全仓/静态/Native/Chrome/UI截图、备份恢复、完整Windows ZIP及最终文档/检查点。
- [ ] 真实WhatsApp、用户原配对链路、真实Provider/账单、macOS按实际环境记录；无用户通过AI设置配置并明确预算时不调用模型。

## 回滚与停止边界

- [x] 可回滚到c888aca的Schema26完整代码及原6B包；本阶段暂未改Schema，新增设置保留不会阻止旧库读取。回滚前仍需保存工作/备份并停自己的测试服务，不能杀用户当前生产后台。
- [x] 新Host需用户先Check、必要时明确ReplaceExisting，保留旧清单和扩展Profile，不卸载/重置浏览器。
- [x] 结束停在6C，不进入6D/6E、支付、手机或跨网同步，不自动发送。
