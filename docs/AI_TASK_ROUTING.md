# 任务级模型路由

日期：2026-11-25。实现：`routeAiTask` 与 AI Core 请求前检查。

- [x] 13类任务：general_chat、customer_analysis、negotiation_strategy、work_review、task_planning、business_reply、translation、writing_polish、image_understanding、speech_recognition、speech_synthesis、memory_extraction、product_analysis。
- [x] 设置为每类任务配置独立 provider/model；助手单次选择覆盖默认路由。只配置一家时，在兼容能力内使用该服务商。
- [x] 多家且没有明确路由时由 UI 选择；不在网络错误、无余额、限流或取消后自动转发其他服务商。禁用立即阻止新请求并取消该服务商活动请求。
- [x] 不兼容的图片/音频/参数发送前拒绝；请求保留实际 provider/model，而非只写推荐模型。
- [x] 客户分析/复盘/任务规划/记忆提取目前仅作为手动输入任务类型与提示词，不连接业务检索、记忆仓库或业务写接口。

建议分配：分析/复盘/规划使用已配置的推理文本模型；视觉、产品图和语音使用对应多模态模型；商务回复/润色可选综合模型。没有把建议分配当作跨服务商授权。备用模型自动故障切换尚未实现，也不因失败重复收费请求。

验收：单服务商、能力不匹配、禁用、地址确认、无授权不发网络、同 requestId 复用均有自动化测试；真实账号跨模型权限需用户配置后验证。
