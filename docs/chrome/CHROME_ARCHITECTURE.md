# Fly Chrome Stage 6A

Chrome extension pages call a constrained MV3 worker. The worker routes Native Messaging requests to the local Dart host. The host verifies the destination using the existing signed, loopback-only Service contract. Business reads and binding changes use the existing Service database executor. Chrome stores only its own random profile ID.

The Side Panel uses the WhatsApp adapter after an explicit toolbar gesture gives temporary access to the active tab. The isolated adapter can read a visible chat heading and text selected inside that chat. Its optional in-page shortcut only requests opening the Side Panel. The worker checks sender ID, origin, top frame, document and tab. Business RPCs are accepted only from trusted extension pages. The Side Panel invalidates old requests when the tab or observed heading changes and requires manual account and contact confirmation.

See [Native Messaging](NATIVE_MESSAGING.md), [Client authorization](CLIENT_AUTHORIZATION.md), [WhatsApp adapter](PLATFORM_ADAPTERS.md), [Identity binding](CHAT_IDENTITY_BINDING.md), and [Privacy and security](PRIVACY_AND_SECURITY.md).
