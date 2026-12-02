# Browser behavior (6E)

- [x] Browser behavior preferences are saved in this extension Profile (non-secret browser preferences only).
- [x] Startup Workspace is opt-in; only runtime.onStartup runs it. A worker-lifetime mutex and session marker prevent duplicate startup work, and an existing exact Workspace URL is reused. It stays in the background unless the user enables activation.
- [x] Default New Tab stays unchanged. No unconditional onInstalled/open-on-worker-wake behavior.
- [x] A tab-specific assistant requires a supported chat route, website permission, enabled preference and no platform dismissal. Facebook Feed and non-Inbox Business pages are excluded.
- [x] Optional small Fly entry uses an ISOLATED closed shadow root, reads no chat content, and can be dismissed persistently per platform. Restore is explicit in Settings.
- [x] Updates enable/disable the tab panel; only explicit user actions call sidePanel.open. No timer reopens a closed panel. Chrome itself handles hiding/restoring already-open tab-specific panels.
- [x] Browser preferences are not Service business/AI consent. No API key, customer or chat content is saved here.
- [x] Separate standard and explicitly selected static New Tab packages are built; no runtime toggle claims a manifest override can be changed dynamically.
- [x] Actual isolated signed Chrome/Native/Service connection, reviewed task persistence and reopening are verified separately from Node fixtures.
- [ ] Actual onStartup/session restoration and original user Profile remain unverified. The command-line-loaded isolated extension did not emit the startup event in this test.

References checked 2026-12-02: [Chrome Side Panel](https://developer.chrome.com/docs/extensions/reference/api/sidePanel), [runtime startup](https://developer.chrome.com/docs/extensions/reference/api/runtime#event-onStartup). Chrome 116+ requires a user interaction for opening the panel. We do not assume newer close-event APIs exist on the declared minimum version.

6E最终验证补充：Chrome可能省略无tabs权限时的Tab.url，工作台去重改用runtime.getContexts（仅本扩展TAB/documentUrls，不读取其他网页URL）。隔离真实Chrome重启后自动连接已验证；命令行临时加载的onStartup未观察到，实际安装后自动启动/恢复仍待用户验收，未通过扩大权限或onInstalled自动打开进行补偿。
