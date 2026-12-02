# Copilot 6E working surface

- [x] Compact connection status, current-chat card and Analysis / Reply / Files / Customer tabs.
- [x] Current ungranted website has one inline permission action; all-site permissions, manual import, scopes and diagnostics live in Settings.
- [x] Translation, polish, phrases and follow-up shortcuts reuse existing tools; no automatic paid request.
- [x] Primary analysis loads configured model metadata if needed, then preserves the original outgoing-data preview and explicit confirmation.
- [x] Starting analysis collapses capture controls to give results room; original capture/history/Memory controls remain available.
- [x] Synthetic transport, actual isolated Chrome rendering: 280 light Chinese, 380 dark Chinese, 600 light English; final21 screenshots and binding/save/preview/confirm/Memory/reply/settings interactions. No horizontal overflow or uncaught script error.
- [x] Remember the preferred configured Provider/model identifiers in extension local preferences; no API Key is stored. Validate availability on metadata refresh; the existing outbound/cost confirmation remains mandatory.
- [x] Files tab now opens the Desktop file palette. The previous browser file picker/preload is paused by explicit user instruction.
- [ ] Real account DOM and actual Provider quality are not verified by this UI fixture.

The rendering test found a real browser-only ConnectionMonitor failure: native timer functions were invoked with a class instance receiver. Default timer wrappers now use globalThis; Node mocks alone had not exposed this failure. A fixture also lacked chat_channels.items; corrected the fixture rather than claiming a Service failure. Evidence: verification/chrome6e_copilot_ui.json. Images: build/chrome-6e/ui/copilot. Run tool/chrome_6e_copilot_ui_test.mjs with the installed Playwright module.
