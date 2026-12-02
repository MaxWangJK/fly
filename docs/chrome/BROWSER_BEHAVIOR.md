# Browser behavior (6E)

- [x] Browser behavior preferences are saved in this extension Profile (non-secret browser preferences only).
- [x] Startup Workspace is opt-in; only runtime.onStartup runs it. A worker-lifetime mutex and session marker prevent duplicate startup work, and an existing exact Workspace URL is reused. It stays in the background unless the user enables activation.
- [x] Default New Tab stays unchanged. No unconditional onInstalled/open-on-worker-wake behavior.
- [x] A tab-specific assistant requires a supported chat route, website permission, enabled preference and no platform dismissal. Facebook Feed and non-Inbox Business pages are excluded.
- [x] Optional small Fly entry uses an ISOLATED closed shadow root, reads no chat content, and can be dismissed persistently per platform. Restore is explicit in Settings.
- [x] Updates enable/disable the tab panel; only explicit user actions call sidePanel.open. No timer reopens a closed panel. Chrome itself handles hiding/restoring already-open tab-specific panels.
- [x] Browser preferences are not Service business/AI consent. No API key, customer or chat content is saved here.
- [ ] An optional, explicitly selected New Tab package is deferred to final packaging; no runtime toggle claims a manifest override can be changed dynamically.
- [ ] Actual browser startup/profile restoration and real signed Native Host integration remain M7 acceptance. Node state-machine tests do not prove them.

References checked 2026-12-02: [Chrome Side Panel](https://developer.chrome.com/docs/extensions/reference/api/sidePanel), [runtime startup](https://developer.chrome.com/docs/extensions/reference/api/runtime#event-onStartup). Chrome 116+ requires a user interaction for opening the panel. We do not assume newer close-event APIs exist on the declared minimum version.
