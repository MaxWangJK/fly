# Stage 6C 受控文件传输

- [x] 已核对[Chrome Native Messaging规范](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)：Host单条输出上限1 MiB。本项目保留64 KiB帧上限，原始分块16 KiB，考虑Base64及AES封装再次Base64的体积，解密响应上限40KB，不一次编码整文件。
- [x] 独立files能力协商，不改变Protocol1/扩展ID/Host。新Host要求发现文件browserFiles=1，旧Service明确提示版本不匹配，旧6B聊天通道继续兼容。
- [x] create先返回preparing ID；服务流式生成带SHA256的有界私有快照。read顺序推进offset，允许上一个分块重试；包含transferId/chunkIndex/offset/data/checksum/endOfFile。complete验证总大小、完整摘要及实际完整快照，才记录完成。
- [x] 最多2个活动会话、16个有界回执，15分钟有效期，单文件上限256 MiB；创建前检查可用磁盘并保留16 MiB余量。快照最多占用两个受支持文件的磁盘，不在Service/Worker无界累积Base64。
- [x] 每次继续核对grant revision、workspace服务实例、principal、fileId/索引版本、实际大小/修改时间/真实路径、客户关联和目标绑定。撤权立即取消，跨客户必须另核对，确认不能替代缺失权限。
- [x] 文件只允许原数据目录files/或attachments/中的普通文件。拒绝绝对路径、..、ADS、数据库/备份/config及目录链接逃逸；临时资源仅cache/browser-transfers下带所有权标志的随机.bin文件。
- [x] 取消/失败/过期/服务退出清理私有快照；重启只清理本模块所有权目录的孤儿快照，旧transferId不继续。正式下载文件和原始文件不删除。
- [ ] M2浏览器接收端将区分小文件有界Blob与大文件写入用户选择位置；不支持时明确降级，不能据Service支持256 MiB就声称平台附件支持。
- [ ] 100KB/1/5/20/50/100/256MB实际Native传输性能和资源峰值留M7执行；单元合成文件不代表真实吞吐。

## 状态与隐私

preparing → authorized → transferring → verifying → completed；paused可重新核验后恢复，cancelled/expired/failed不能继续读取。用户必须确认create，目标绑定及跨客户确认固定于该传输；切会话不自动把文件交给新客户。

浏览器可见校验和与业务元数据，不可见磁盘路径。日志不记录正文/Base64。传给浏览器/第三方的数据不能承诺撤回；attachment_prepared仍是未知发送状态。原聊天Capture/Analysis检查点不参与文件传输。
