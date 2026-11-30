# Chat identity binding

The Service stores a bounded record keyed by a digest of the WhatsApp platform, user-confirmed account and contact. The database itself is the workspace boundary, and the local OS credential vault and authenticated browser profile control access. The mapping stores customer ID, version and the latest idempotency receipt. An unbind leaves a versioned empty entry so an older request cannot recreate a removed binding.

The existing `app_settings` table holds the namespaced `browser.chatBinding.v1.*` entries. This keeps schema 25 and lets ordinary full database backups include bindings without a migration. All writes use an explicit confirmation, a separate browser scope, an expected version, and the existing Service transaction boundary. The browser does not store contact identifiers or business data persistently. On deleted customers, lookup indicates that the stored association is stale.
