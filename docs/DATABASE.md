## Schema28：未入CRM联系人（2026-12-07）

- [x] `chat_conversations.customer_id`允许NULL，原客户ID、会话ID及子表外键全部保留；仅聊天本地表重建，不改原客户/订单/财务表。
- [x] `copilot_cache_usage(principal,day,task,hits)`按本机浏览器主体和日期统计零请求复用，保留90天；不含正文。
- [x] `app_settings`复用`copilot.contact.<hash>`隐藏身份映射、`copilot.guide.<task>`提示词版本、`business.phrase-folders.v1`短语树和原背景键；重要写入使用事务、scope、版本和命令回执。
- [x] SQLite create/copy/drop/rename迁移在原Service升级事务内，先官方Backup API一致快照，升级后foreign_key_check。真实27 NOT NULL+消息/检查点迁移、故障恢复和完整备份恢复实测，仅隔离数据。
- [x] 会话转客户不换原会话ID，后续按完整业务作用域查询，不能重新计算ID并制造重复会话；原背景复制到客户作用域且原副本保留。
- [ ] 生产库升级尚未执行；回滚需预升级数据库/完整备份配套旧程序，不支持把28库交给旧版本盲开。

## 当前增量：Schema27（2026-12-07）

- orders.profit_recognized_month为可空SQLite日期列（Drift时间戳），归一为当地年月首日；NULL表示未确认利润。
- 旧26升级仅加列、重建orders同步触发器，不清空outbox、不回填历史订单。取消订单不计入首页确认利润。
- 保存经原订单仓储、Service唯一executor及事务；旧版本对象不得覆盖新利润归属。升级前Backup API一致快照及失败恢复沿用DatabaseSafety，旧26程序不能直接打开27库。
- 实测证据见CRM_ORDER_20261207_REPORT.md；历史阶段的Schema26描述仅属历史。

# Fly 数据库、存储与迁移设计

## Chrome 6D：Schema26保持

- [x] 原chat_conversations.platform启用严格四值；省略platform缺省whatsapp。既有绑定app_settings键加入对应平台但旧WhatsApp算法不变。原主键/七表/双检查点/关系保留。
- [x] chat_channels与chat_sources仅受控来源投影，无表或Schema迁移。共享Memory必须同客户及权限/来源有效，候选不自动确认。
- [x] 截图复用attachments、file_folders及service_commands幂等回执；owner_type library/customer，实体仍files/相对路径。新截图不创建ai_attachments或AI Job，普通完整备份按既有附件清单携带，临时内存/OS密钥不入备份。
- [ ] 真实平台数据和跨电脑迁移未验。回滚旧Schema26程序不需降级，但不具备新平台能力；不可用Schema25程序打开。


## Chrome 6C：继续schema26，不新增表

- [x] 文件读取原attachments/file_folders/tags及真实customer/order/payment/cost关联；收藏/最近复用app_settings的browser.files.v1.<principal摘要>，话术复用business.phrases.v1；无独立文件或Chrome主库。
- [x] 文字与媒体结果持久在原ai_jobs/options_json.quick，kind=media区分媒体，普通历史不默认带入；原ai_messages/ai_attachments/ai_usage_ledger继续使用。聊天来源删除清理派生Quick正文，不动原双检查点或以模型摘要替代业务。
- [x] service_commands记录短期确认后的客户/任务组合操作、话术、请求别名及媒体附件所有权，事务与原业务写入一致。备注/沟通/日期/任务均为既有实体，保留原ID/关联/版本/金额语义，无6C数据库迁移。
- [x] 新增完整业务备份实际恢复到全新隔离目录，核对话术、收藏、客户、任务、AI结果/回执与关联文件；OS凭据和缓存未带入。原Schema25→26升级/失败恢复测试仍保留，不能把代码回滚当降级数据库。
- [ ] 历史按浏览器principal隔离，迁移需保留原Chrome Profile并重新在新机授权；新Profile不会自动接管其他Profile的私有快捷历史。真实平台迁移/macOS继续未验。

## Chrome 6B：schema26 本机聊天

- [x] 七张附加聊天表/索引，复用原Drift执行器、AI/Memory；原53个声明业务表/ID/关系、app_settings绑定保持，OS授权不移入普通数据库。
- [x] 原根锁/独占连接及Backup API快照后增量迁移。隔离25升级、失败恢复、25快照实际还原，以及100条消息/修订/检查点完整备份还原通过。
- [x] 分析复用请求以原service_commands的chat.ai.alias操作保存Job ID及请求摘要；不复制聊天正文，不增加调度数据库，同一请求在服务重启后保持幂等。
- [x] 旧迁移测试的目标更新为26，业务字段/金额/关系断言不减。旧25程序不能盲开26库；回滚须恢复对应快照到隔离目录。
- [ ] 不用用户生产库测试；macOS未验。详见chrome/CHAT_DATA_MODEL.md。

## P1 第五阶段：继续schema25，无新迁移

- [x] `ai_jobs.options_json.workflow`保存版本化场景/对象/缓存/有界行动、taskId、人工复盘、独立人工回复草稿及有限修订/执行反馈/原分析引用；未复制AI作业/消息/用量或业务表。人工修改不覆盖原模型结果和内部分析。
- [x] `service_commands`继续承担确认与执行幂等；原task.create与行动结果同事务，失败回滚。术语是enterprise memory的term.*结构正文，沿用版本、权限和删除。53个Drift业务声明及既有ID/软删除/outbox不变。
- [x] 完整备份实际恢复后重启、重放执行回执不重复建任务，工作流/人工复盘/术语可读、Key缺席、schema25及integrity_check通过；只用隔离合成库。
- [ ] 未发生25→26升级，不能把无迁移称为新的失败迁移演练；既有旧库升级/故障恢复仍由原回归验证。交付及安全回滚见[第五阶段报告](P1_STAGE_05_REPORT.md)。

## P0 第四阶段增量：schema25

- [x] 仅新增五张本机记忆表及索引，原业务/AI表及ID不替换；复用Service同executor和service_commands。结构和回滚见[记忆存储](AI_MEMORY_STORAGE.md)。
- [x] 七项隔离测试确认24升级快照、六类记忆、真正完整恢复、稳定来源/版本及中文空格路径迁移；实际用户库未升级。旧24程序不能打开25库。
- [x] Windows阶段最终验收763通过/3跳过/零失败，实际升级、故障恢复和备份恢复已测，见[第四阶段报告](P0_STAGE_04_REPORT.md)；不把下方历史schema22/24描述作为当前版本，macOS仍未验证。

## P0 第三阶段：schema24不变

- [x] 不修改53个原Drift业务声明、主键、关系、软删除、同步outbox或金额语义。没有新Schema迁移，不新增盲目索引或用生产库测试。
- [x] `ai_settings/id=business.v1`保存Provider/地址隔离授权、模板/修订、保留策略及本地workspace/user UUID；不会保存API Key。
- [x] `ai_jobs.options_json.business`保存上下文v1、真实来源/指纹/范围、分析ID/用途及人工备注确认；结果/失败/用量继续复用现有AI表。详见[分析存储](AI_ANALYSIS_STORAGE.md)。
- [x] 固定SQL投影在库内过滤/分页/聚合，条件绑定参数；没有面向AI的SQL接口、任意表CRUD或业务写入。
- [ ] 历史schema21/22不得直接打开24；代码回滚及第三阶段旧AI历史过滤风险见[报告](P0_STAGE_03_REPORT.md)。

## 当前 schema24：本机 AI（2026-11-25）

- [x] `ai_settings(id,json)` 保存非秘密配置；API Key只放OS凭据。
- [x] `ai_conversations(id,title,created_at)`；`ai_messages(id,conversation_id,role,content,request_id,attachments_json,created_at)`，会话/作业外键级联。
- [x] `ai_jobs` 保存UUID/hash、会话、provider/model/task、状态/partial/错误、usage/price/options JSON、费用/币种、耗时/时间、prompt版本/实际文本/hash与finishReason；重启遗留作业标interrupted，不重发。
- [x] `ai_attachments(id,name,mime,relative_path,size,created_at)`；实体在 `attachments/ai/UUID`。不使用用户文件名构造磁盘路径，清理独占附件。
- [x] `ai_usage_ledger`独立保存请求ID、服务商/模型/任务、状态、用量、价格快照、费用/币种、耗时/时间，不存输入、输出、Prompt或附件。删除对话保留该凭证，预算不会归零；终态与结果同事务记录。
- [x] `ai_schema.dart`在现有增量迁移中建六表和索引，不改Drift生成代码、旧主键或Sync白名单。schema22→24先快照；代码降级不等于DB降级。临时库重开、完整备份恢复与无Key检查通过，真实用户库未用于测试。
- [ ] 大库/macOS未验证；下方21快照和22章节是历史增量。当前AI详情见[Provider设计](AI_PROVIDER_DESIGN.md)。

## P0 schema22 实施更新

- [x] `service_commands`：command_id TEXT主键、request_hash、operation、result_json、created_at及时间索引。只用于本机命令幂等，同业务修改/outbox同一事务，未进入同步实体白名单。
- [x] 原53个声明业务表、UUID、外键、软删除和旧关系保留；没有修改生成代码或替换主键。原仓储新增事务内即时读取，避免watch缓存返回旧version。
- [x] 正式Service先取得根目录锁和同一SQLite连接的独占锁，Backup API保存升级前快照，然后将连接交给Drift。失败关闭连接并恢复快照，保留失败文件。
- [x] schema21→22保留记录、故障注入恢复、WAL一致快照、真实备份还原已有临时库测试；当前真实用户库仍保持schema21，未用于新功能测试。
- [ ] Mac与断电/拔盘等故障矩阵未验证。完整表字段仍参考下方schema21快照，schema22增量以本节及service_metadata.dart为准。

代码回滚不等于DB降级。详见[备份恢复](BACKUP_AND_RESTORE.md)。普通.db快照不含附件实体，完整v2备份需ZIP与共享对象目录一起迁移。

审查日期：2026-11-24。现状来自新建内存AppDatabase，**未打开用户业务库**。详细字段类型、默认值、外键、索引和触发器见[实际schema21快照](architecture/audit_20261124/schema21.json)。下面的现有结构和后续设计必须区分，不以设计表冒充已迁移数据。

## 当前数据库

- [x] 当前工作区SQLite schema21，53张Drift声明表，另外10张同步辅助表，总63张非sqlite内部表、138个同步触发器。每个白名单业务表有insert/update/delete捕获。
- [x] `sync_workspace_contexts`在切换空间时按需建立，不包含在刚创建的63张表内。字段时钟/跨空间状态还会编码到sync_state值中，不是另一套隐形业务库。
- [x] 新内存库的外键开关为1；生产文件连接请求WAL。内存探针SQLite版本3.53.4仅是测试运行时，不据此宣称所有发布包都使用相同原生SQLite。
- [x] 业务关联以UUID/稳定ID为主，任务内置inbox例外。复合主键、纯配置表、金额/日期约定各不相同，不把所有表假设为相同CRUD模型。
- [x] 多数字段有updated_at/deleted_at/version，但并非每表都有版本或外键。家庭六表等部分关联依靠仓储事务校验；同步元数据版本与业务行version也不能混用。

## 现有声明表：主键、字段与关联

以下字段取自SQLite实际建表结果；`→`是数据库外键。没有外键的文本引用需继续审查仓储约束，不能仅看列名推断已强制一致性。

| 表 | 主键 | 现有字段 | 外键关联 |
| --- | --- | --- | --- |
| `app_settings` | key | key, value, updated_at | —（不代表没有业务引用） |
| `attachments` | id | id, folder_id, display_name, sha256, thumbnail_relative_path, last_opened_at, deletion_batch, owner_type, owner_id, file_name, original_name, relative_path, mime_type, file_size, document_type, created_at, updated_at, deleted_at | folder_id → file_folders.id (NO ACTION) |
| `cargo_packages` | id | id, name, type, length_mm, width_mm, height_mm, weight_grams, default_section_quantity, color_value, allow_rotate_x, allow_rotate_y, allow_rotate_z, stackable, created_at, updated_at, deleted_at | —（不代表没有业务引用） |
| `checklist_items` | id | id, task_id, title, is_completed, sort_order, created_at, updated_at, completed_at, deleted_at, version | task_id → tasks.id (CASCADE) |
| `container_presets` | id | id, name, inner_length_mm, inner_width_mm, inner_height_mm, door_width_mm, door_height_mm, max_payload_grams, color_value, is_built_in, created_at, updated_at | —（不代表没有业务引用） |
| `container_sections` | id | id, plan_id, section_index, name, start_xmm, length_mm, created_at, updated_at | plan_id → loading_plans.id (CASCADE) |
| `customer_categories` | id | id, name, tag_id, color_value, is_active, sort_order, created_at, updated_at, deleted_at, version | tag_id → tags.id (NO ACTION) |
| `customer_contacts` | id | id, customer_id, name, role, email, phone, whatsapp, facebook, linked_in, note, is_primary, sort_order, created_at, updated_at, deleted_at, version | customer_id → customers.id (CASCADE) |
| `customer_custom_field_definitions` | id | id, name, type, sort_order, created_at, updated_at, deleted_at, version | —（不代表没有业务引用） |
| `customer_custom_field_values` | customer_id, definition_id | customer_id, definition_id, value, created_at, updated_at, deleted_at, version | definition_id → customer_custom_field_definitions.id (CASCADE); customer_id → customers.id (CASCADE) |
| `customer_follow_ups` | id | id, origin, quick_action_date, quick_snapshot, customer_id, followed_up_at, channel, content, next_action, next_action_type, next_follow_up_date, created_at, updated_at, deleted_at, version | customer_id → customers.id (CASCADE) |
| `customer_notes` | id | id, customer_id, content, color_value, sort_order, created_at, updated_at, deleted_at, version | customer_id → customers.id (CASCADE) |
| `customer_sources` | id | id, name, color_value, is_active, sort_order, created_at, updated_at, deleted_at, version | —（不代表没有业务引用） |
| `customer_statuses` | id | id, name, color_value, is_active, sort_order, created_at, updated_at, deleted_at, version | —（不代表没有业务引用） |
| `customer_tag_links` | customer_id, tag_id | customer_id, tag_id | tag_id → tags.id (CASCADE); customer_id → customers.id (CASCADE) |
| `customers` | id | id, name, company_name, country, city, address, website, whatsapp, email, phone, facebook, linked_in, alibaba, instagram, wechat, customs_info, email_normalized, whatsapp_normalized, phone_normalized, category_id, status_id, source_id, priority, notes, follow_up_recurrence, next_action, next_action_type, next_follow_up_date, last_follow_up_at, sort_order, created_at, updated_at, deleted_at, version | source_id → customer_sources.id (NO ACTION); status_id → customer_statuses.id (NO ACTION); category_id → customer_categories.id (NO ACTION) |
| `daily_reviews` | day_key | day_key, answers_json, revision, created_at, updated_at | —（不代表没有业务引用） |
| `dashboard_daily_focuses` | day_key | day_key, content, created_at, updated_at | —（不代表没有业务引用） |
| `dashboard_focus_histories` | id | id, focus_type, content, effective_date, created_at | —（不代表没有业务引用） |
| `dashboard_focuses` | id | id, focus_type, content, created_at, updated_at | —（不代表没有业务引用） |
| `factories` | id | id, name, contact, phone, address, note, color_value, created_at, updated_at, deleted_at | —（不代表没有业务引用） |
| `family_accounts` | id | id, name, kind, opening_minor, archived, updated_at | —（不代表没有业务引用） |
| `family_categories` | id | id, name, income, color_value, archived, updated_at | —（不代表没有业务引用） |
| `family_debts` | id | id, name, party, borrowed, opening_minor, due_date, note, updated_at, deleted_at | —（不代表没有业务引用） |
| `family_entries` | id | id, kind, amount_minor, account_id, target_account_id, category_id, plan_id, debt_id, recurrence_key, refund_of, booked_date, note, created_at, updated_at, deleted_at | —（不代表没有业务引用） |
| `family_plans` | id | id, kind, name, month, category_id, limit_minor, end_date, archived, updated_at, deleted_at | —（不代表没有业务引用） |
| `family_schedules` | id | id, name, amount_minor, category_id, account_id, day_of_month, start_month, enabled, updated_at | —（不代表没有业务引用） |
| `file_folders` | id | id, parent_id, name, sort_order, created_at, updated_at, deleted_at, deletion_batch | parent_id → file_folders.id (NO ACTION) |
| `file_tag_links` | file_id, tag_id | file_id, tag_id | tag_id → file_tags.id (NO ACTION); file_id → attachments.id (NO ACTION) |
| `file_tags` | id | id, name, normalized_name, color_value | —（不代表没有业务引用） |
| `knowledge_favorites` | article_id | article_id, created_at | —（不代表没有业务引用） |
| `loading_plan_groups` | id | id, plan_id, cargo_package_id, section_id, entry_id, needs_review, allow_stack, quantity, rows, columns, layers, empty_slots, bounding_length_mm, bounding_width_mm, bounding_height_mm, position_xmm, position_ymm, position_zmm, rotation_x, rotation_y, rotation_z, color_value, sort_order, created_at, updated_at | cargo_package_id → cargo_packages.id (NO ACTION); plan_id → loading_plans.id (CASCADE) |
| `loading_plans` | id | id, name, container_preset_id, max_payload_grams, clearance_mm, created_at, updated_at, deleted_at | container_preset_id → container_presets.id (NO ACTION) |
| `note_blocks` | id | id, note_id, type, sort_order, content_json, created_at, updated_at | note_id → workspace_notes.id (NO ACTION) |
| `note_folders` | id | id, parent_id, name, sort_order, created_at, updated_at, deleted_at, deletion_batch | parent_id → note_folders.id (NO ACTION) |
| `note_tag_links` | note_id, tag_id | note_id, tag_id | tag_id → tags.id (CASCADE); note_id → workspace_notes.id (CASCADE) |
| `notification_delivery_logs` | id | id, entity_type, entity_id, scheduled_time, delivered_at | —（不代表没有业务引用） |
| `order_cost_entries` | id | id, order_id, amount_minor, currency, cost_type, occurred_at, attachment_id, created_at, updated_at, deleted_at | order_id → orders.id (CASCADE) |
| `order_files` | id | id, order_id, payment_id, file_name, original_name, document_type, local_relative_path, file_size, mime_type, created_at, updated_at, deleted_at | payment_id → order_payments.id (NO ACTION); order_id → orders.id (CASCADE) |
| `order_notes` | id | id, order_id, content, color_value, sort_order, created_at, updated_at, deleted_at, version | order_id → orders.id (CASCADE) |
| `order_payments` | id | id, order_id, amount, currency, payment_type, paid_at, method, note, attachment_id, created_at, updated_at, deleted_at | order_id → orders.id (CASCADE) |
| `order_production_items` | id | id, order_id, factory_id, product_id, quantity_milli, unit, unit_price, sales_amount, factory_cost, factory_cost_currency, production_status, factory_order_status, color_value, note, sort_order, created_at, updated_at, deleted_at | product_id → products.id (NO ACTION); factory_id → factories.id (NO ACTION); order_id → orders.id (CASCADE) |
| `order_statuses` | id | id, name, color_value, is_active, sort_order, created_at, updated_at, deleted_at, version | —（不代表没有业务引用） |
| `order_tag_links` | order_id, tag_id | order_id, tag_id | tag_id → tags.id (CASCADE); order_id → orders.id (CASCADE) |
| `orders` | id | id, order_number, customer_id, status_id, priority, importance, urgency, currency, base_profit_currency, exchange_rate_micros, sales_amount, tax_refund, tax_refund_currency, inland_cost, port_charges, other_cost, other_income, order_date, delivery_date, notes, sort_order, created_at, updated_at, deleted_at, version | status_id → order_statuses.id (NO ACTION); customer_id → customers.id (NO ACTION) |
| `products` | id | id, name, unit, note, created_at, updated_at, deleted_at | —（不代表没有业务引用） |
| `reminders` | id | id, task_id, remind_at, kind, is_enabled, created_at, updated_at, deleted_at, version | task_id → tasks.id (CASCADE) |
| `section_cargo_entries` | id | id, section_id, cargo_package_id, cargo_snapshot, quantity, orientation, place_on_bottom, allow_stack, horizontal_placement, manual_quantity_override, color_override, created_at, updated_at | cargo_package_id → cargo_packages.id (NO ACTION); section_id → container_sections.id (CASCADE) |
| `tags` | id | id, scope, name, color_value, is_active, created_at, updated_at, deleted_at, version | —（不代表没有业务引用） |
| `task_lists` | id | parent_id, id, name, color_value, created_at, updated_at, deleted_at, sort_order, version | —（不代表没有业务引用） |
| `task_tags` | task_id, tag_id | task_id, tag_id | tag_id → tags.id (CASCADE); task_id → tasks.id (CASCADE) |
| `tasks` | id | id, title, description, status, priority, importance, urgency, start_date, due_date, is_all_day, list_id, created_at, updated_at, completed_at, deleted_at, sort_order, version, recurrence_rule, recurrence_end_at | list_id → task_lists.id (NO ACTION) |
| `workspace_notes` | id | manual_sort_order, id, folder_id, linked_knowledge_article_id, title, is_favorite, created_at, updated_at, deleted_at, deletion_batch, revision | folder_id → note_folders.id (NO ACTION) |

### 同步辅助表

| 表 | 主键 | 字段 | 外键关联 |
| --- | --- | --- | --- |
| `lan_changes` | seq | seq, data | —（不代表没有业务引用） |
| `lan_devices` | id | id, name, token_hash, revoked | —（不代表没有业务引用） |
| `lan_mutations` | mutation_id | mutation_id, request_hash, result | —（不代表没有业务引用） |
| `lan_records` | entity_type, record_id | entity_type, record_id, version, data, deleted_at | —（不代表没有业务引用） |
| `sync_conflicts` | id | id, data, resolved | —（不代表没有业务引用） |
| `sync_control` | id | id, applying | —（不代表没有业务引用） |
| `sync_incoming` | entity_type, record_id | entity_type, record_id, data | —（不代表没有业务引用） |
| `sync_metadata` | entity_type, record_key | entity_type, record_key, sync_id, sync_version, local_updated_at, deleted_at, sync_status, payload | —（不代表没有业务引用） |
| `sync_outbox` | ordinal | ordinal, mutation_id, entity_type, record_key, base_version, changed_fields, payload, operation, created_at, dispatched | —（不代表没有业务引用） |
| `sync_state` | key | key, value | —（不代表没有业务引用） |

### 重要关系与兼容约定

```mermaid
erDiagram
  task_lists ||--o{ tasks : contains
  tasks ||--o{ checklist_items : owns
  tasks ||--o{ reminders : schedules
  customers ||--o{ customer_contacts : owns
  customers ||--o{ customer_follow_ups : tracks
  customers ||--o{ orders : places
  orders ||--o{ order_payments : receives
  orders ||--o{ order_cost_entries : incurs
  orders ||--o{ order_production_items : produces
  file_folders ||--o{ attachments : contains
  workspace_notes ||--o{ note_blocks : contains
  loading_plans ||--o{ container_sections : divides
  container_sections ||--o{ section_cargo_entries : places
```

- [x] `attachments`是共享附件/文件记录，owner_type/owner_id表达多态业务所有权；旧order_files同时保留。财务attachment_id可为旧单ID或新JSON多ID数组，应使用FinancialAttachmentIds编解码，不能当普通外键拆掉。
- [x] `customers.category_id/status_id/source_id`分别为级别、状态、来源；旧客户标签关联仍保存，界面简化不等于已删表。
- [x] daily_reviews.answers_json同时承载复盘方案/问答，需要复用原编解码和逐问题合并，不能AI覆盖整段JSON。
- [x] `family_*`六表是本机家庭财务，整数分、当地日期文本；明确不进入现有同步，不作为默认AI记忆。
- [x] 同步白名单46表、排除设备本地路径/缩略图路径等列，app_settings只有themeMode/locale/colorPalette参与同步。notification_delivery_logs和家庭财务等不在白名单。
- [ ] 后续增加新表不等于自动允许同步或AI访问；必须单独定义数据分级、事件、迁移与导出策略。

## 当前存储、备份与访问机制

- [x] 主数据根目录由FlyDataRootService管理，应用支持目录settings.json保存dataRootPath；桌面推荐Documents/FlyData，Android共享fly目录/平台通道，iOS Documents/fly。真实路径不能写死在新代码中。
- [x] `main.dart`通过`AppDatabase.atDataRoot(root)`创建后台NativeDatabase连接并覆盖Riverpod provider；默认provider仍在任务presentation中，需迁移装配归属。
- [x] 根目录包含fly.db、files、attachments、orders、customers、backups、logs；文件业务身份是ID+相对路径，托管导入可计算SHA256，缩略图/分享副本属于可清理派生数据。
- [x] ManagedFileStorage校验相对路径/文件名；旧LocalAttachmentStorage路径拼接的防护不完全相同。Service加入外部调用前统一实际根路径、链接/联接与TOCTOU防护，不能直接开放任意路径参数。
- [x] 自定义根目录迁移复制后验证整棵目录，保留源目录并切配置；当前还会复制旧数据库WAL/SHM。未来进程化后必须停写协调，不能把普通文件复制当作在线数据库迁移。
- [x] FlyBackupService通过VACUUM INTO建立一致SQLite快照；普通业务附件随包，files库由LibraryBackupStore的SHA256对象仓库+library-manifest记录，降低重复存储。
- [x] v2备份依赖ZIP与其旁边对象库（`.fly-file-objects`）一起迁移；不能只拷ZIP就宣称包含全部实体。恢复会校验对象哈希、元数据版本和SQLite integrity_check。
- [x] 备份恢复先解压到暂存目录，检查版本/完整性，预恢复备份、切换和回滚目录；电脑自动备份工作线程且按空闲调度，手机不自动备份。数据库内家庭财务也随整库备份。
- [ ] 归档解压防越界、符号链接、解压总量/压缩比、文件快照与数据库一致性、磁盘不足/取消、中断恢复仍需安全与故障注入专项测试。现有CRC/哈希不等同签名或加密。
- [ ] 当前SQLite与备份没有通用端到端加密承诺，API Key在OS凭据库而非业务备份；跨设备恢复需要重新授权Key或用户另行加密导出。

## 目标访问层与数据目录

- [ ] 先抽无Flutter依赖的连接工厂：路径由上层显式注入，NativeDatabase/Drift驻服务数据层；path_provider、文件选择器等保留平台adapter。
- [ ] 定义QueryService和CommandService，按客户/任务/订单逐域封装仓储。scope/workspace/principal、验证、expectedVersion、确认票据、幂等、操作日志是边界责任，不散到widget。
- [ ] 同一用户数据目录一个权威写入进程；新服务稳定后UI不再同时直接持有可写连接。读视图通过API流/事件刷新，跨进程Drift watch不能假定自动感知所有外部写入。
- [ ] 写事务顺序：权限与版本复核→领域校验→业务行更新→操作日志/幂等结果→原sync trigger/outbox→提交→发布事件；文件先暂存，提交后引用，失败可补偿，不把文件复制伪装成SQL事务。
- [ ] 根目录锁、数据版本、实例身份、待迁移标记及恢复日志位于本机元数据；实例发现路径只能用户可读，Token/Key不写普通JSON。
- [ ] settings/keychain/缓存/日志保持各自生命周期；用户导出需包含业务库、实体文件、记忆和AI结果的可选清单，以及机器无关manifest。基础导出/恢复不得要求高级授权或联网。

## 新增模型（设计，尚未建表；schema不得凭设计递增）

| 拟新增表组 | 关键字段与关联 | 保存/同步范围 |
| --- | --- | --- |
| workspace_identity / client_grants | workspace UUID、客户端、公钥/短期会话引用、scopes、撤销、过期 | 本机权限，不同步认证秘密 |
| operation_log / command_results | actor、command、实体、前后版本、摘要、idempotencyKey/result | 事务审计；内容最小化，业务事件可同步但认证票据不发出 |
| ai_providers | providerId、endpoint、model、能力、secretRef、配置版本 | 仅配置/引用；Key不在表中，不进普通备份 |
| ai_jobs / ai_job_inputs / ai_results | 状态、来源ID/版本/hash、授权快照、幂等指纹、模板/模型版本、usage/cost、结果 | 本机持久化；明示选择才经用户存储备份；官方禁止接收 |
| memory_items / memory_evidence / memory_revisions | 事实/推断、owner、来源、有效期、置信度、冲突、审核/撤销 | 本机；按对象权限和用户选择同步 |
| search_documents / FTS5 | entityId、workspace、type、文本hash、源版本、权限标签 | 本机派生可重建，不把索引当主资料 |
| sync_segments / device_acks | 每设备seq/hash/parent、已应用事件ID、墓碑、确认水位 | 用户自有同步包，无官方中转 |

新增AI/记忆结果先保持不进入旧46表同步；每组须有明确迁移版本与快照。向量索引后期经测量再引入，数据库扩展许可证和二进制分发另审。

## 迁移与回滚（ADR-004）

- [ ] 先冻结/记录schema21为现状，导出Drift schema快照，覆盖旧版本到新版本的forward migration；新建库、升级库、已有软删/待发outbox/多附件与家庭私有表都测试。
- [ ] 原型health不接数据库、不改变schema。业务迁移阶段每次只改一个领域或一组表；先双实现契约比对，后单写切换，禁止双写两套权威库。
- [ ] 升级前拿独占维护锁、停接新写请求、完成正在运行事务、创建数据库和实体清单的可恢复备份；维护状态允许UI显示恢复进度，但不吞用户写入。
- [ ] 开库后检查user_version与Service支持范围，较新版本只提示并拒绝写入，禁止删除库重建、清空outbox或盲目降级。
- [ ] schema迁移、数据回填、FK/integrity校验和迁移日志成功后才切启动标记；失败保留原备份/暂存和明确错误码。迁移日志不含客户正文。
- [ ] 代码rollback用Git revert模块检查点；数据库rollback仅使用升级前完整快照，明确升级后的新增写入需另导出，不能承诺自动无损降级。纯代码模块无需重置数据库。

## BYOS同步与备份区别

- [ ] Drive首阶段只做用户明确选择的加密备份；下一阶段才做增量协同。绝不把运行中fly.db/WAL放入Drive同步目录或网络共享让多设备同时打开。
- [ ] 协同格式：workspaceId、schema/protocolVersion、deviceId、单调seq、parentHash、事件ID、对象引用、墓碑、每包签名/AEAD；每设备独立不可变文件名，上传重复无害。
- [ ] 以本机事务应用与事件去重提交游标；断线重放、乱序/缺段/远端删除、配额不足、设备离线、时钟错误均有确定恢复路线。压缩/墓碑清理只有所有保留设备确认水位后才允许；长期离线设备先重建快照。
- [ ] 字段合并复用现有规则，金额流水保留稳定事件ID不做简单求和/最后时间覆盖；客户重复身份融合需确定策略，不能AI猜测后直接删记录。
- [ ] Drive OAuth用PKCE/本机回调与最小scope，token在OS凭据库；可见备份目录用用户可访问方式，appDataFolder只考虑隐藏配置，不能冒充用户可见完整导出。

技术依据：[SQLite WAL不适合跨机器网络文件系统](https://www.sqlite.org/wal.html)、[FTS5](https://www.sqlite.org/fts5.html)、[Drive应用数据目录](https://developers.google.com/workspace/drive/api/guides/appdata)、[Drive续传上传](https://developers.google.com/workspace/drive/api/guides/manage-uploads)。这些能力有官方文档支持，不代表Fly已实现。

## 验收清单

- [ ] 数据访问层：权限矩阵、事务回滚、并发expectedVersion、同key重复请求/异内容重放、确认过期/跨对象复用、参数越界都必须测试。
- [ ] 迁移：旧schema夹具、新库、待发送记录、文件引用、UTF-8/大数字/本地日期、跨版本拒绝，以及杀进程/空间不足后的恢复。
- [ ] 备份：移动目录、ZIP+对象库完整迁移、对象损坏、未来版本、恶意归档、链接越界和真实隔离恢复；禁止拿真实用户数据做自动测试。
- [ ] 同步：三设备不同时间编辑、离线重复/乱序/删改冲突、设备撤销、墓碑压缩，旧LAN跨版本兼容；证明官方业务出站为零。
