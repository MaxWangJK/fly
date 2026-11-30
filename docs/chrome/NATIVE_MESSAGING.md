# Native Messaging

The development extension keeps ID `aedkbfkpaakddjnknbdaehlnlcbfkeia` and host name `com.flyproduct.workspace.dev`. Chrome and Native Host use bridge protocol 1. Service 1.4.1 advertises `browser.chat.bindings.v1` alongside existing capabilities. Stage 6A's extension can still connect to Service 1.4.0 for Workspace; binding controls require the newer capability.

Requests have separate IDs and timeouts. An individual timeout settles only its own request, and expired or duplicate replies are ignored. A real port disconnect settles in-flight requests from that generation. The next user action can reconnect. Browser writes are never automatically resent. The Service checks expiry and replay prevention independently of the port.

The Windows host, workspace locator, and browser subscription grants are separate. Start-up errors distinguish missing Chrome registration, missing Desktop discovery, absent Service discovery, and discovery with a missing credential. The registered Windows binary may still be an older protocol-compatible version. Close Chrome before replacing the Host in-place, or keep the currently registered compatible Host for basic pairing.
