# 浏览器启动与新标签页

统一设计及当前实现见[BROWSER_BEHAVIOR.md](BROWSER_BEHAVIOR.md)。默认不打开Workspace、不接管New Tab、不抢焦点；用户明确启用才处理runtime.onStartup，getContexts去重。可选新标签页包通过静态manifest override实现，与标准包二选一使用同一ID。

隔离命令行扩展加载未观察到runtime.onStartup，实际启动/会话恢复仍待用户验收；不能以手动打开一个Workspace页面证明自动启动已通过。
