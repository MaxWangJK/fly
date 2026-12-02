> 2026-12-02：用户已暂停插件文件库及浏览器内存传输路线。当前6E入口见DESKTOP_FILE_LIBRARY.md；以下是保留兼容代码的历史设计，不代表本轮新增交付。

# Stage 6C File Bridge

- [x] 使用原attachments/file_folders/file_tags及客户/订单/收付款关联；不建立浏览器磁盘索引或第二个库，原聊天七表及分析检查点不变。
- [x] 固定请求`{view,payload}`经可信扩展页→Worker→Protocol1 Host→签名/AES-GCM loopback `/v1/browser/files`。fileId/folderId按索引解析，不能提交磁盘路径。
- [x] list/folders/metadata、标签与名字搜索、图片/文档/视频/产品资料分类。产品资料是现有显式产品/目录标签，不按文件名猜测业务关联；客户范围来自真实外键。
- [x] 原files.list只读目录；新files.metadata.read、files.customer.read（另需customers.read）、files.preview、files.transfer、files.recent.read、files.favorites.write均须Desktop单独批准，默认不选。
- [x] 收藏/最近使用写入原app_settings按浏览器principal隔离的browser.files.v1命名空间；保留操作类型和sent=unknown，不把准备或下载记作已发送。最多200收藏/100最近，不为此迁移Schema26。
- [x] 缩略图复用Desktop已生成的真实PNG缓存，限制体积/宽高并核对原图更新时间；无缓存时明确不可用。不会用预览许可返回原图、HTML、SVG脚本或Office宏。Dart Service不加载dart:ui，尚无独立后台图片解码器。
- [ ] File Picker、文件性能及完整Native/Chrome链路在M2/M7继续验收；当前源码存在不表示实机发送已验证。

## 操作

`list / folders / metadata / thumbnail / favorites / recent / favorite`

`transfer_create / transfer_status / transfer_read / transfer_pause / transfer_resume / transfer_cancel / transfer_complete`

固定参数、分页及错误码在源码browser_file_service.dart中校验。页面不持有OS秘密、Desktop token或SQL权限。外部网页不能自报已确认或越过Worker信任边界。
