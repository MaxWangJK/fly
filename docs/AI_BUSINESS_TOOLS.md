# AI 业务工具与本地接口

权威注册表：`lib/core/ai/business/business_tools.dart`。名称唯一、版本1、只读；每个工具发布输入/输出 JSON Schema、权限、敏感级别、最多50条及3000ms超时。额外参数、SQL、文件路径、表名、未知工具、错误日期、非法枚举均拒绝。

## 公共参数和结果

`page`＝limit(1–50，默认20)/offset(0–100000，默认0)。`period`＝from/to，严格 YYYY-MM-DD，当地日期、含结束当天。`customerFilters`＝query(名称或公司模糊匹配)、country/status/category/priority/tag(准确匹配)、due、sort(created_desc/followup_asc)、period、page。`taskFilters`＝query(标题)、id、status(open/completed)、priority(none/low/medium/high)、listId、dateField(due/created/completed)、period、page；默认due按到期日，缺少时取开始日，另可明确按创建日或完成日。

每项结果含 tool/version/module、items、total、returned、nextOffset、truncated、missing、sources、criteria、snapshotHash。sources 的 module/id/关联ID/updatedAt/version/指纹由本机投影生成；统计来源标注 aggregate，不伪造逐条记录ID。数据库秒时间戳保持原单位，日期键保持原文。

## 已实现工具

| 工具 | 参数 | 输出及权限 |
| --- | --- | --- |
| search_customers | customerFilters | 基础客户页；customers |
| get_customer_profile | 必填id | 单个基础档案，不隐式读取备注和联系方式；customers |
| get_customer_contacts | 必填id、page | 客户主联系方式及关联联系人；customers+contacts |
| get_customer_notes | 必填id、page | 原人工备注及独立便签，可能有旧迁移重复；customers+notes |
| get_customer_activity | 必填id、period、page | 跟进记录，不虚构订单变更历史；customers+followups |
| get_inactive_customers | days(1–3660，默认30)、page | 至少N自然日未跟进、准确天数；无时间数量单列；customers |
| get_customer_statistics | customerFilters、days | 本地总数、国家/状态分组、待跟进、未知联系时间、月新增；customers |
| search_tasks | taskFilters | 未删除任务页；tasks |
| get_today_tasks | page | 当地今天已安排的未完成任务，不含未排日期任务；tasks |
| get_overdue_tasks | page | 全天/定时分别判断、逾期自然日；tasks |
| get_task_statistics | taskFilters | 全部匹配任务作为分母、完成/待办/逾期、比例和清单分布；tasks |
| get_work_schedule | taskFilters | 直接读取已有任务日期安排，不写计划；tasks |
| search_products | query、kind(product/cargo)、page | 产品和包装分类型，不能用名称自动关联；products |
| get_product_details | 必填id、kind | 产品主档或货物尺寸重量；products |
| compare_products | 必填id、otherId、kind | 同类型两条完整结构化数据；products |
| get_product_assets | 必填id、page | product owner 索引：名称/类型/大小，绝无路径或实体字节；products+assets |
| get_product_prices | 必填id、period、page | 历史订单行单价/单位/币种；products+orders+prices |
| get_work_records | period、page | 已完成任务与每日聚焦；records |
| get_work_reviews | period、page | 原 daily_reviews 答案、修订号；reviews |
| get_work_statistics | period | 创建/完成任务、新增客户、跟进、每日聚焦计数；records+tasks+customers+followups |
| compare_work_periods | 必填from/to/otherFrom/otherTo | 各事件日期的两时段计数及差值，不推算工时；同上 |
| get_business_goals | 无 | 已有聚焦目标文本，无数值销售KPI；goals |
| search_orders | id、customerId、status、period、page | 基本订单与状态，不返回金额/备注/客户姓名；orders |
| get_sales_statistics | period、page | 按币种/订单状态分页金额，另按付款发生日期汇总回款；orders+sales |

客户/订单/产品、相关父对象与子记录软删除均做相应筛选。国家/状态分组最多50、月趋势最多36个月，超过范围标识；时间、未知字段和金额口径见返回 missing，不由模型重新算数。价格与金额按现有最小币种单位，不能跨币种求和或把默认0视为已确认商业承诺。

## 认证 API

全部位于原回环服务，沿用 desktop Bearer 身份；business token、网页 Origin 与未认证请求不能访问。无 URL 凭据，无浏览器 CORS 放行。

| 方法/路径 | 内容 |
| --- | --- |
| GET /v1/ai/business/configuration | 工具Schema、权限、模板、当前授权和限制，无Key |
| PUT /v1/ai/business/configuration | provider/baseUrl/permissions，或 templates/retainContext；不接受任意设置 |
| POST /v1/ai/business/preview | provider/baseUrl/question/calls/template/contextBytes/queryId/object/excludedSources；返回本机预览，不调用AI |
| DELETE /v1/ai/business/queries/:id | 取消尚在查询的请求或使该预览失效 |
| POST /v1/ai/requests | 原AI请求，可加入businessPreview；服务核对其问题、地址、权限及数据指纹 |
| GET /v1/ai/business/intents/:requestId | 解析已成功的business_intent作业，严格校验JSON及当前权限；不执行查询 |
| POST /v1/ai/business/analyses | offset/limit查询本机业务分析历史，不联网 |
| GET /v1/ai/business/analyses/:requestId | 作业、来源、人工备注与当前有效性，不重新分析 |
| PUT /v1/ai/business/analyses/:requestId | 只修改note/confirmed，不修改业务事实或模型结果 |
| DELETE /v1/ai/business/analyses/:requestId | 删除此分析和对应消息，保留无正文用量凭证 |

示例预览（需事先为当前接收方授权customers）：

```json
{"provider":"deepseek","baseUrl":"https://api.deepseek.com","question":"找出30天没有联系的客户","calls":[{"tool":"get_inactive_customers","parameters":{"days":30,"limit":20}}],"template":"followup"}
```

错误使用原 `{error:{code:...}}` 安全响应：BUSINESS_PERMISSION_DENIED、INVALID_BUSINESS_QUERY、BUSINESS_TOOL_NOT_FOUND、BUSINESS_TARGET_NOT_AUTHORIZED、BUSINESS_CONTEXT_STALE/EXPIRED、BUSINESS_QUERY_LIMIT/TIMEOUT。未知异常不反射SQL、正文或密钥。
