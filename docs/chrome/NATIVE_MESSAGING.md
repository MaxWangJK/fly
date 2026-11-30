# Native Messaging

## Stage 6B (local)

Protocol remains **1**. The new Host `ping` advertises `chatHistory: true`; the extension checks this before a `chat` operation. An old Protocol1 Host can continue pairing/Workspace; new chat requests require the matching Host, with an explicit compatibility error rather than silently changing registration.

Service1.5.0/schema26 adds the encrypted `/v1/browser/chat` path. Native request≤32KB, frame≤64KiB, Service clear response≤40KB (before encryption), source batch≤24KB. Unknown/oversized/truncated frames fail closed. Async analysis returns a Job ID promptly; later status/result/cancel use separate requests. No AI key/desktop token enters Chrome. Tests of raw AOT Host frames and real Service are separate from real Chrome registry/account acceptance.

The development extension keeps ID `aedkbfkpaakddjnknbdaehlnlcbfkeia` and host name `com.flyproduct.workspace.dev`. Chrome and Native Host use bridge protocol 1. Service 1.4.1 advertises `browser.chat.bindings.v1` alongside existing capabilities. Stage 6A's extension can still connect to Service 1.4.0 for Workspace; binding controls require the newer capability.

Requests have separate IDs and timeouts. An individual timeout settles only its own request, and expired or duplicate replies are ignored. A real port disconnect settles in-flight requests from that generation. The next user action can reconnect. Browser writes are never automatically resent. The Service checks expiry and replay prevention independently of the port.

The Windows host, workspace locator, and browser subscription grants are separate. Start-up errors distinguish missing Chrome registration, missing Desktop discovery, absent Service discovery, and discovery with a missing credential. The registered Windows binary may still be an older protocol-compatible version. Close Chrome before replacing the Host in-place, or keep the currently registered compatible Host for basic pairing.
