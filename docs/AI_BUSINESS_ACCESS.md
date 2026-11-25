# AI 业务只读访问

日期：2026-11-25，P0 第三阶段。实施与验证结果见 [报告](P0_STAGE_03_REPORT.md)。

## 当前链路

- [x] Desktop → 已认证 `/v1/ai/business/*` → BusinessAccess → LocalBusinessService.readForAi → BusinessReadRepository → 原 Service 唯一 Drift executor。
- [x] 复用客户、任务、产品、复盘、订单原表、旧主键及软删除定义。没有第二个数据库连接或第二套业务写入接口；新仓储仅是旧业务服务的有界只读投影。
- [x] 普通 AI 不调用业务查询；指定对象和业务模式需显式选择范围。基础本地查询不需要模型、密钥或网络。
- [x] 官方服务器不处于请求路径。AI 仅接收经过本机校验及预览的 JSON 数据，不能取得数据库、SQL、路径、凭据或客户端 token。
- [ ] 第四阶段长期记忆、向量索引、后台全库分析、Agent 写操作均不在本阶段。

## 实际业务审查

| 实际来源 | 现有数据与关系 | 本阶段读取范围与缺失 |
| --- | --- | --- |
| `app_settings` 的 profile.name/avatar | 本机名字及头像 | 不默认读取；没有结构化企业业务画像或全局账号体系；不开放任意设置 |
| customers → categories/statuses/sources | 名称、公司、国家、城市、网站、优先级、分类/状态、联系时间、版本 | 基础投影排除联系方式、地址、备注、海关资料、自定义字段；没有独立销售阶段、结构化采购意向 |
| customer_contacts / notes / follow_ups | customer_id 外键，独立版本/软删除 | 三类分别授权；跟进提供日期、内容及下一行动；不将缺少联系时间当作长期未联系 |
| tags / customer_tag_links | 客户标签与分类 | 仅明确 tag 名称筛选，不改现有隐藏标签 UI |
| tasks → task_lists | 日期、全天、状态、优先级、说明、完成时间、版本 | 清单、日历和四象限共享同一事实源；没有 customer_id，不用姓名猜测任务归属 |
| products | 名称、单位、备注、更新时间 | 无主档 SKU、材质、颜色、规格、MOQ、认证、标准价、产品分类/标签 |
| cargo_packages | 长宽高 mm、重量 g、货物类型 | 装柜包装独立来源，无 product_id；不得把包装尺寸当产品技术参数 |
| attachments | owner_type/owner_id 与文件元数据 | 仅确有 product owner 关联的索引，默认不读实体，不按文件名猜关联，不返回路径 |
| order_production_items → products/orders | 数量、单价、销售金额、工厂成本等 | 仅单独授权的历史订单单价、单位、订单币种；不冒充产品标准价，不读成本 |
| daily_reviews | day_key、answers_json、revision | 同时保留经典 q1–q11 和 flight.v1 引导/周复盘字段；无独立月复盘表 |
| dashboard_daily_focuses | 每日人工聚焦内容 | 与已完成任务组成有明确定义的工作记录；没有独立工时记录系统 |
| dashboard_focuses | 人生/周/月聚焦、座右铭等 | 只取主动填写的 mainMission/monthlyFocus/weeklyFocus；不读座右铭，不生成数值 KPI |
| orders → customer/status，order_payments | PI/订单、币种金额、状态、收款 | 基本订单与金额分别授权；无正式报价版本表、销售确认/利润确认字段；银行、成本和支付附件不接入 |
| workspace_notes / 加密书籍与阅读记录 | 笔记块及资料库包 | 本阶段不扫描笔记和书籍，不建立复杂知识库 |
| family_* | 家庭账户、预算、账单、债务等 | 始终排除，没有可授予的工具权限 |

## 复用与计算

- [x] 原 LocalBusinessService、AiRepository、AiCore、AiProvider、凭据与备份模块原位复用。为避免旧 watch-all → 内存筛选带来的全库加载，新只读投影在 SQLite 内完成 WHERE、COUNT、GROUP BY、LIMIT/OFFSET。
- [x] 程序计算客户数量/国家/状态/新增月趋势、需跟进/未知联系时间、任务完成分母和逾期、工作时段比较以及分币种订单/回款。
- [x] 联系和逾期按本机当地日期；日期闭区间转换为次日零点前，全天任务在到期日结束前不算逾期，定时任务比较当前时刻；跨天数用日历日计算，不用整除 24 小时处理夏令时。
- [x] 缺少工时、确认利润、报价、数值 KPI 时明确不可用，不补零或编造。订单金额不等于成交额、回款或利润。

## 约束与使用

在设置 → AI → 业务数据权限与分析模板，为“仅本地查询”或具体接收方开启必要类别。打开助手，选择业务模式或指定对象，输入问题，查询并预览；可分页、移除范围或排除记录。查看本地结果不调用模型。只有主动点击发送并确认接收方后，才持久化作业并调用该 Provider。

业务模式没有自动写业务、自动发客户消息、静默更换 Provider 或无限工具循环。复杂问题可主动选择一次模型辅助解析；解析本身只收到问题和允许的工具定义，校验失败退回手动范围。

客户详情可进入指定对象分析。历史分析入口可查看结果、来源、备注/人工确认及删除；客户/任务来源支持跳转。产品与复盘没有稳定的对象路由，本阶段只展示其真实来源及本地快照，不新增大规模页面重构。
