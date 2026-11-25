# 本机业务存储与迁移

与安装目录分离，现有 `FlyData/fly.db` 和文件相对路径保留。未为了建议布局搬迁数据库到 `database/`，避免破坏已有附件和旧程序关联。

```text
FlyData/
  fly.db                     SQLite 业务库
  files/                     文件库
  attachments/               附件
    ai/                      主动提供的AI附件和合成音频（UUID文件名）
  orders/; customers/        历史业务附件
  backups/                   ZIP、数据库快照、共享备份对象
  logs/; cache/              可清理的非业务目录
  .fly-service.lock          OS 文件锁；不备份
  .fly-service.json          发现信息，无认证秘密；不备份
```

`FlyDataRootService` 统一选择和保存根目录，`DataPaths` 管理数据库/备份/缓存/发现路径；现有受控文件存储适配器仍维护具体相对路径。尚未机械替换每个旧模块的 `p.join`；没有新增硬编码的用户磁盘位置。OS 凭据不在此目录，普通配置不保存 API Key。

- [x] 首次使用可采用默认文档目录或选择既有数据根目录；重装时确认使用已有 fly.db，服务检查 schema 兼容性。
- [x] 设置 → 文件与存储：查看、打开、更改并迁移；后台服务页显示占用。
- [x] 迁移保存草稿，关闭 UI DB、停止服务，锁定源和目标，检查目标为空、路径不互相包含、写权限、可用空间。
- [x] 数据库用 SQLite Backup API；关联文件逐文件 SHA-256 核对，目标 DB 做 integrity/foreign-key 检查，成功后才保存新根目录。
- [x] 源目录保留；容量不足/损坏/验证失败不会切换设置。失败产生的目标副本不被当作成功数据，也不会删除源目录。
- [ ] 真实 macOS、UNC/映射盘/离线磁盘/系统权限拒绝与超大文件迁移的完整平台矩阵验收。

迁移是明确确认的操作，不是直接改配置。请不要把活跃数据库放到网络共享或网盘同步目录供多设备同时写入。升级不覆盖业务数据库；卸载默认保留业务目录。清理 cache 不等于清理 files/attachments。

失败后从原目录继续工作；再次迁移请选择空目标。不要手工合并两个 fly.db。若手工复制备份，ZIP 和 `.fly-file-objects` 必须一起带走，详情见[备份说明](BACKUP_AND_RESTORE.md)。
