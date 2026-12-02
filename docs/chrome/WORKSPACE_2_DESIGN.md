# Workspace 2.0 implementation status

## Layout and navigation preferences

- [x] Compact six-card overview, three real records per preview, bounded totals and full-list navigation. Data uses the existing Service projection; no production sample records.
- [x] Explicit layout editor: order by drag or keyboard buttons, visibility, normal/wide sizes and reset. Normal cards cannot be dragged.
- [x] Explicit website bookmarks: create/edit/remove, title initials, no remote icon lookup or browser-history/bookmark permissions. Only HTTP(S) URLs without embedded credentials are accepted. User clicks open with noopener/noreferrer.
- [x] Layout/bookmarks live in existing Service app_settings under a hash of extension/Profile. No schema migration. Versioned transaction updates reject stale saves; an identical retry does not create another revision. Scope/grant revision is rechecked before returning/committing.
- [x] Corrupt/incompatible layout falls back without changing its database row; replacement requires explicit save. Ordinary reads do not erase user data.
- [x] Dedicated workspace.preferences.read/write scopes. The fixed v1 trust preset stays frozen. Newly enabled/migrated v2 adds these two normal capabilities; old v1 clients need explicit Desktop migration or individual manual grants.
- [x] Actual isolated Chrome rendering with synthetic transport: 1280 light, 1000 dark, 600 Chinese; nine screenshots. Edit/reorder/hide/bookmark/save/reload/conflict-preserved-draft and customer pagination interaction passed without overflow/page error.
- [x] Customer/task detail and reviewed edits plus order/financial projection are implemented below. Files now open the Desktop file palette by explicit user request; the browser does not list/preload files.
- [x] Actual signed isolated Chrome/Native/Service connection and reviewed task persistence verified; see P1_STAGE_06E_REPORT.md. Original user Profile is untouched.
- [ ] Bookmark drag/favorite/current-tab variants and low-frequency Desktop parity are not complete; no claim of full Desktop parity.

See verification/chrome6e_workspace_ui.json. UI fixtures prove rendering and state transitions, not actual Service integration. Backend isolated database tests independently verify persistence, profile isolation, version conflicts, invalid URLs, restart, revoke and non-destructive corrupt-row fallback.

## Workspace fixed business operations (6E source, verification in progress)

- [x] `workspace`/`business_detail` and `business_options` accept only customers, tasks or orders with bounded IDs/fields. Browser responses exclude Desktop-only full records, customer contact fields and customer notes.
- [x] `business_preview` creates a principal/grant/object/version-bound five-minute plan (maximum 64); repeated requestId is stable and changed content is rejected. No business write happens during preview.
- [x] `business_commit` accepts only previewId plus confirmed=true. It cannot substitute fields. Original LocalBusinessService commands run in a transaction, preserve existing fields/IDs, retain command receipts and check authorization before/after writes. Repeated confirmation returns the same receipt. Source changes reject stale updates.
- [x] Customer/task patches allow only explicit business fields. No delete, money, arbitrary settings, SQL, path or shell field. Task completion calls the existing repository completion method and keeps its completion timestamp behavior.
- [x] Browser-side full-width lists open modal detail drawers; closing leaves the list/query in place. Only changed fields are patched; long untouched descriptions remain complete. Review locks inputs until returning to edit or confirming.
- [x] 6E-M5-C: PI order search and single status filter; order details, reviewed creation for an existing customer, narrow status/delivery patch, persisted idempotent receipts and customer/version revalidation. Customer options support bounded name/company search. No money/payment/cost write API.
- [x] Optional order financial projection checks orders.financial.read independently, reuses OrderFinancialSummary, preserves currency/null semantics and warns on absent cost records; oversized child sets return explicit unavailable. V3 requires explicit Desktop enable/migration; V1/V2 remain frozen.
- [x] Order/previous bridge/trusted business joint18 tests, Node38, actual isolated Chrome three UI combinations and analyzer clean. First option-query limit and Drift extension import failures were corrected and retested; they are not described as an initial all-green run.
- [ ] Rich customer notes/channel overview, low-frequency Desktop parity and actual production accounts remain outside this verified browser subset.

Routes remain the authenticated/encrypted `/v1/browser/workspace` operation. Discovery/status advertises `browserWorkspaceBusiness` / `workspaceBusiness` independently from Service version. Existing schema26/native Protocol1 remain unchanged.
