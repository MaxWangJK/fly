# AI 行动中心

- [x] 草稿复用`ai_jobs.options_json.workflow.actions`，最多12项。模型只能给标题、说明、优先级、建议日期、成果和完成标准；真实行动ID、workspace/user、关联客户及来源Job由本机绑定，不能接受模型指定对象或权限。
- [x] 本机任务写入默认关闭。共享面板逐项编辑→受控预览→勾选写入许可并明确确认→本地服务重检→原`LocalBusinessService.command(task.create)`→同事务保存真实任务ID、执行状态及`service_commands`回执。暂不批量自动接受。
- [x] proposed→approved→executed在一次事务完成，中途不留“已批准但未创建”状态；reject/cancel不创建任务。业务失败回滚任务与回执，再记录安全failed状态，需本人修正后重试。过期和来源/权限变化会拒绝执行。
- [x] 同commandId回执幂等；不同commandId再次确认已执行行动也返回同一taskId；同一事务的数据目录唯一executor和版本校验防止并发重复。重启不自动执行草稿。
- [x] 保存不可变原分析来源；本行动事务带来的任务变化另记`localExecutionBaseline`，只用于检查剩余行动。不会把旧结果宣传为已更新分析；其他编辑、权限/来源变化仍阻断。
- [x] 任务实际使用原收集箱/重要性/截止时间/说明字段。原任务没有客户外键，关联保存在行动元数据和任务说明中，不改原主键/表。执行结果可读取真实任务当前状态。
- [ ] 浏览器/手机身份、批量确认、自动客户状态修改、报价及订单写入均未开放。普通business token/网页无法调用desktop AI API；模型没有这些命令工具。

接口（均在`/v1/ai`下）：`GET/PUT workflows/configuration`；`POST workflows/actions/preview`；`POST workflows/actions/mutate`；`GET workflows/results/{jobId}`。预览最多32份、有效2分钟；行动默认7天有效，业务数据变化可更早失效。正文不复制到独立缓存表。

M2专项与原服务最终联合17项8秒通过，analyze无问题15.2秒，覆盖本地零模型工作台、逐项编辑确认、关闭写入、对象伪造/删除、权限撤销、重复/重启、同计划多条采纳及真实任务失败回滚；最终全量/Windows验收另见阶段报告。
