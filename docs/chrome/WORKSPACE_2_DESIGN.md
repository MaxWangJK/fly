# Workspace 2.0 implementation status

## Layout and navigation preferences

- [x] Compact six-card overview, three real records per preview, bounded totals and full-list navigation. Data uses the existing Service projection; no production sample records.
- [x] Explicit layout editor: order by drag or keyboard buttons, visibility, normal/wide sizes and reset. Normal cards cannot be dragged.
- [x] Explicit website bookmarks: create/edit/remove, title initials, no remote icon lookup or browser-history/bookmark permissions. Only HTTP(S) URLs without embedded credentials are accepted. User clicks open with noopener/noreferrer.
- [x] Layout/bookmarks live in existing Service app_settings under a hash of extension/Profile. No schema migration. Versioned transaction updates reject stale saves; an identical retry does not create another revision. Scope/grant revision is rechecked before returning/committing.
- [x] Corrupt/incompatible layout falls back without changing its database row; replacement requires explicit save. Ordinary reads do not erase user data.
- [x] Dedicated workspace.preferences.read/write scopes. The fixed v1 trust preset stays frozen. Newly enabled/migrated v2 adds these two normal capabilities; old v1 clients need explicit Desktop migration or individual manual grants.
- [x] Actual isolated Chrome rendering with synthetic transport: 1280 light, 1000 dark, 600 Chinese; nine screenshots. Edit/reorder/hide/bookmark/save/reload/conflict-preserved-draft and customer pagination interaction passed without overflow/page error.
- [ ] Full customer/task detail/edit workflows, richer order data, finance overview, file administration and remaining high-frequency operations are still M5 work. The current list is not described as full browser Desktop parity.
- [ ] Bookmark drag/favorite/current-tab variants, actual signed Chrome/native integration and original user Profile remain unverified/not complete.

See verification/chrome6e_workspace_ui.json. UI fixtures prove rendering and state transitions, not actual Service integration. Backend isolated database tests independently verify persistence, profile isolation, version conflicts, invalid URLs, restart, revoke and non-destructive corrupt-row fallback.
