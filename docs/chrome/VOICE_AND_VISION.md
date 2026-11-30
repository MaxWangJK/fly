# 独立图片与语音

- [x] 在原回复工具选择“图片与语音”，用户手动选择本地文件，可本地图片/音频预览；没有麦克风权限、录音、聊天媒体扫描或绕过平台下载。
- [x] 独立默认关闭的 ai.media.read / ai.media.invoke / ai.media.attachments；文本/聊天分析许可不继承。仅可信Workspace/Copilot经过 tools 的固定 media 视图，默认无客户/聊天/Memory上下文。
- [x] 复用原AiCore的image_understanding / speech_recognition、模型能力与路由、OS凭据、预算/Job/Usage/取消。模型登记能力用于可用性筛选，不代表真实效果通过；界面明确显示未验证。
- [x] 原附件规则：PNG/JPEG/GIF/WebP、PCM WAV/MP3；单文件≤7MiB、音频≤300秒，原魔数/实际音频时长校验，非上述类型明确不可用。不宣称支持任意PDF、视频、HEIC或语音消息编码。
- [x] 导入先明确确认本机AI附件副本，不收费；16KiB分块/块与整体SHA256/严格offset/单活动上传/5分钟过期、有界7MiB Service内存，Worker不累积Base64。暂停页面/换文件/撤权清理自己的传输，不改原文件。
- [x] 完成附件复用ai_attachments及attachments/ai，服务端真实目录/链接/文件hash与principal所有权逐次核对，浏览器不传任意路径。不属于当前浏览器的Desktop附件ID不能冒用。
- [x] 单次模型预览/费用未知再确认，固定附件/要求；Job和Usage继续持久化，媒体与普通Quick历史分别展示，同预览并行准入与UUID幂等；失败/取消不自动付费重试。来源变化/撤权不能返回有效结果。
- [x] 识别结果可编辑/复制，保留用户同时编辑；明确选“翻译或润色”才转入独立文本工具，仍需新预览和单次费用确认，不静默链式收费。结果/附件可清理，费用回执保留，其他Job仍使用的附件不会被删除。
- [x] 6项隔离后端用例14秒通过，包括原PCM WAV语音路由、真实文件落盘、分块重试/校验、相同预览单Job、撤权、其他principal隔离及原Usage表；与Quick联合13项24秒通过。analyze31.2秒零问题；三尺寸15张Chrome实际渲染合成服务截图通过，不能视为实际Provider或Native传输验收。
- [ ] 真实模型图片/语音质量、其他Provider及账单未验证，本轮0次真实调用；须用户在AI设置手动配置并明确预算后另验。
- [ ] 网页/区域截图保存到原客户附件尚未实现；本轮未为此新增第二套文件仓库或不受控路径入口。此增强项不阻塞6C核心交付。

没有新增依赖或Schema；元数据仅复用ai_jobs.options_json.quick（kind=media）及原service_commands。普通AI历史不会自动加入媒体结果，媒体导入也不推进聊天分析或采集检查点。
