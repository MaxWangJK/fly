# Fly Chrome Stage 6A

## Stage 6B local extension

Extension0.2.0 / Service1.5.0 / Protocol1 / schema26. The fixed development ID and Host name are unchanged. ChatRepository uses the formal Service executor. BrowserChatService binds requests to the approved principal/account/conversation/customer/version and distinct scopes. ChatAnalysis adds a trusted in-process AiCore workflow; it reuses credentials, model adapters, durable jobs, cancellation, usage and Fly Memory. The extension contains no standalone CRM, primary chat DB or AI key.

See CHAT_DATA_MODEL.md, CHAT_CAPTURE.md, CHAT_INCREMENTAL_ANALYSIS.md and AI_CHAT_WORKFLOW.md for actual limits, migration, state and unknowns. Stage6C files, Stage6D additional platforms and Stage6E Workspace redesign are outside this delivery.

Chrome extension pages call a constrained MV3 worker. The worker routes Native Messaging requests to the local Dart host. The host verifies the destination using the existing signed, loopback-only Service contract. Business reads and binding changes use the existing Service database executor. Chrome stores only its own random profile ID.

The Side Panel uses the WhatsApp adapter after an explicit toolbar gesture gives temporary access to the active tab. The isolated adapter can read a visible chat heading and text selected inside that chat. Its optional in-page shortcut only requests opening the Side Panel. The worker checks sender ID, origin, top frame, document and tab. Business RPCs are accepted only from trusted extension pages. The Side Panel invalidates old requests when the tab or observed heading changes and requires manual account and contact confirmation.

See [Native Messaging](NATIVE_MESSAGING.md), [Client authorization](CLIENT_AUTHORIZATION.md), [WhatsApp adapter](PLATFORM_ADAPTERS.md), [Identity binding](CHAT_IDENTITY_BINDING.md), and [Privacy and security](PRIVACY_AND_SECURITY.md).
