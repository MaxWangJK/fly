> 2026-12-02：用户已暂停插件文件库及浏览器内存传输路线。当前6E入口见DESKTOP_FILE_LIBRARY.md；以下是保留兼容代码的历史设计，不代表本轮新增交付。

# Stage 6D 活动传输续期

- [x] 真实AOT压力测试发现旧固定15分钟期限会截断仍在推进的慢速大文件；已改15分钟无推进超时，成功推进数据块才刷新期限，创建起最多1小时。重复块、状态查询不能延长；暂停仍受空闲/硬上限约束。
- [x] 维持原2个活动、最多256MiB、16KiB帧、逐块/整体哈希、每块权限/绑定/源文件与真实路径复验；没有为性能放宽安全校验或缓存文件句柄。
- [x] 假时钟＋真实文件回归通过；最终原生数据见../P1_STAGE_06D_REPORT.md及verification/chrome6d_native_file_profile.json。传输原始吞吐优化仍留6E，不能把期限修补当作吞吐提升。

最终6D七档100KiB至256MiB的AOT Host/Service/真实磁盘矩阵全部通过；256MiB708.931秒（0.361MiB/s），瓶颈为逐块Native往返。暂停/Host重启恢复、撤权及快照清理通过；不是Chrome下载或平台发送验收，速度仍需后续专项优化。

以下是6C历史机制/测量，不当本次最终矩阵：

# Stage 6C 受控文件传输

- [x] 已核对[Chrome Native Messaging规范](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)：Host单条输出上限1 MiB。本项目保留64 KiB帧上限，原始分块16 KiB，考虑Base64及AES封装再次Base64的体积，解密响应上限40KB，不一次编码整文件。
- [x] 独立files能力协商，不改变Protocol1/扩展ID/Host。新Host要求发现文件browserFiles=1，旧Service明确提示版本不匹配，旧6B聊天通道继续兼容。
- [x] create先返回preparing ID；服务流式生成带SHA256的有界私有快照。read顺序推进offset，允许上一个分块重试；包含transferId/chunkIndex/offset/data/checksum/endOfFile。complete验证总大小、完整摘要及实际完整快照，才记录完成。
- [x] 最多2个活动会话、16个有界回执，15分钟有效期，单文件上限256 MiB；创建前检查可用磁盘并保留16 MiB余量。快照最多占用两个受支持文件的磁盘，不在Service/Worker无界累积Base64。
- [x] 每次继续核对grant revision、workspace服务实例、principal、fileId/索引版本、实际大小/修改时间/真实路径、客户关联和目标绑定。撤权立即取消，跨客户必须另核对，确认不能替代缺失权限。
- [x] 文件只允许原数据目录files/或attachments/中的普通文件。拒绝绝对路径、..、ADS、数据库/备份/config及目录链接逃逸；临时资源仅cache/browser-transfers下带所有权标志的随机.bin文件。
- [x] 取消/失败/过期/服务退出清理私有快照；重启只清理本模块所有权目录的孤儿快照，旧transferId不继续。正式下载文件和原始文件不删除。
- [x] M2浏览器接收端区分≤20MiB有界Blob与大文件流式写入用户选择位置；不支持写入接口时明确降级。逐块/整体摘要验证，Worker不收集整文件Base64；实际Chrome保存选择器/平台附件上限仍未验，不能据Service支持256MiB冒称平台已支持。
- [x] M7连续分块实测发现旧512项防重放上限触顶，扩大到有界8192项，保留完整有效时间窗且不提前逐出nonce；重放仍拒绝，达到容量返回429 busy，Host/Worker区分繁忙，文件重试最多3次。8192连续认证、重放/有界拒绝及过期恢复已测试。
- [x] 最终AOT Host/Service的100KiB、1/5/20/50/100/256MiB真实文件矩阵全部通过分块/整体摘要及落盘；Host重启、暂停/恢复、取消/撤权清理通过。大文件约0.19–0.39MiB/s，Service采样峰值约54.9MiB/Host40.9MiB；并行负载、本机隔离链路，不能当平台速度。详见../P1_STAGE_06C_REPORT.md及verification原始数据。
- [x] Chrome真实Downloads API另验100KiB/1MiB/20MiB，headless自动保存后独立落盘校验；隔离浏览器整棵进程树峰值约495.1MiB（含生成测试数据），不是扩展独占内存或256MiB流式写入验收。
- [ ] 物理保存对话框/大文件File System Access及真实平台附件仍未验；不把原生矩阵冒充浏览器或WhatsApp完整链路。

## 状态与隐私

preparing → authorized → transferring → verifying → completed；paused可重新核验后恢复，cancelled/expired/failed不能继续读取。用户必须确认create，目标绑定及跨客户确认固定于该传输；切会话不自动把文件交给新客户。

浏览器可见校验和与业务元数据，不可见磁盘路径。日志不记录正文/Base64。传给浏览器/第三方的数据不能承诺撤回；attachment_prepared仍是未知发送状态。原聊天Capture/Analysis检查点不参与文件传输。
