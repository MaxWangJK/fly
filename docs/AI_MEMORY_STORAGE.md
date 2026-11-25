# Fly Memory 本机存储

第四阶段实现使用正式Dart Service的同一Drift executor，schema **25**；原53个业务声明表、主键和关系不变。未新增AI Job/Usage/分析历史副本。验收以[阶段报告](P0_STAGE_04_REPORT.md)为准。

| 本机表 | 职责 |
| --- | --- |
| memory_items | workspace/user/业务对象ID、六类记忆、语义事项、正文、知识性质、确认/生命周期、锁定/置顶、版本、有效期、权限及提取来源 |
| memory_sources | 一条记忆的多个来源引用：原工具/参数、真实记录ID、版本/更新时间/指纹；不是任意路径或原始资料副本 |
| memory_revisions | 修改前版本及来源快照、操作类型/操作者/时间；用户可以永久清理 |
| memory_update_states | 按对象与显式查询范围保存实际处理过的来源指纹、成功job、错误及缓存条件；不存另一份分析正文 |
| memory_suppressions | 已拒绝/删除事项与原依据的不可逆摘要；不保存已删记忆正文，避免同依据改写后立即再生成 |

记忆类型为user/customer/enterprise/product/work/experience。客户/产品绑定既有ID，不以姓名合并；企业及用户资料仍属于当前本地workspace/user，不表示多租户企业账号已经实现。

所有外部写操作经MemoryService、参数/对象验证、expectedVersion、事务及既有service_commands幂等回执；回执仅ID/状态，不存记忆正文。模型只能输出候选JSON，不拥有记忆管理接口。

价格、任务、订单等实时主记录不被记忆替代。模型置信度不解释为概率；通过来源状态、人工确认、冲突与有效期解释可信范围。

完整备份、数据库备份和目录迁移沿用[备份恢复](BACKUP_AND_RESTORE.md)。五表及其引用随SQLite一致快照保存；普通备份不导出OS密钥。schema24升级前必须保存一致快照，新库不能给旧24程序直接打开。回滚先停止服务，在隔离目录恢复升级前库，保留当前资料与关联文件。

永久删除是应用层清理，不承诺对SSD、WAL、离线备份做物理取证擦除；独立AI分析和已有备份可能仍含相关内容，需单独按保留政策清理。本地删除不能撤回第三方已处理数据。
