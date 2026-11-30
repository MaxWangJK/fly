# 聊天采集与历史范围

- [x] 输入：用户当前选择的页面文字、明确点击后的已渲染消息、粘贴、主动选择的文字/JSON导出。没有后台全联系人扫描、自动切会话、内部Store、隐藏请求或自动附件下载。
- [x] activeTab只由用户工具栏操作授予；页面权限错误与Service连接状态分开。适配器仅在顶层WhatsApp页面运行，选择内容必须属于当前聊天DOM。
- [x] 最多100条已渲染消息，导入5MiB/10000条，单条8000字符；保存每批最多100条/24000 UTF-8字节。网页结构不兼容时提示选中文字/导入，不伪装读取成功。
- [x] 可选择当前输入范围、最近数量及有可靠带时区时间的日期范围。普通文本导出的本地时间仍保留原文，不能猜测时区/日月顺序。缺少可靠时间时拒绝自动日期筛选。
- [x] JS状态机idle→identifying→previewing→capturing→saving_batch→checking_boundary，终态partial/completed/cancelled/interrupted/failed；预留授权与用户手动加载历史状态。没有自动滚动驱动。
- [x] 会话/文档/标签页/绑定/代次变化清空敏感显示并停止后续批次；已确认保存的批次仍保留。停止按钮不受保存忙状态阻塞。
- [x] 优先平台ID去重。无ID导出按文件摘要和出现序号保守标识，因此两个相同OK不会无条件合并；同一导出重复导入幂等。文件变化后的无ID重叠不冒充可靠去重，保留不确定性。
- [x] 批次回执和Capture Cursor同事务；只保存成功范围。旧锚点缺失标记gap，不通过最大时间戳跳过缺口。首次unknown，重复范围也不被称为完整连续历史。
- [x] 本地删除保留去重墓碑，默认抑制重新导入。用户必须勾选明确恢复后重新确认保存；本地删除不删除第三方平台消息，旧备份可能仍含记录。

平台规则核查依据：[Chrome activeTab](https://developer.chrome.com/docs/extensions/develop/concepts/activeTab)、[WhatsApp条款](https://www.whatsapp.com/legal/terms-of-service)。当前没有取得自动历史采集的明确适用许可，因此保持关闭；这不是对任何账号/地区的平台许可结论。
