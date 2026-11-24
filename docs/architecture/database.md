# Database

## Historical Fly V1 schema

```mermaid
erDiagram
  TASK_LIST ||--o{ TASK : contains
  TASK ||--o{ CHECKLIST_ITEM : owns
  TASK ||--o{ REMINDER : schedules
  TASK ||--o{ TASK_TAG : labeled
  TAG ||--o{ TASK_TAG : applies
```

All business IDs are UUID strings except the stable built-in `inbox` list ID. Tables use `createdAt`, `updatedAt`, optional `deletedAt`, and `version`. Tasks also store `sortOrder`.

Foreign keys are enabled. WAL is requested for the on-disk connection. Indexes cover active tasks by due date, list/sort, importance/urgency, checklist task/sort and reminder task/time.

## Sorting

New tasks use gaps of 1024. The repository exposes a deterministic rebalance path when an ordered list is committed. A production refinement can use midpoint assignment for the common single move and rebalance only when gaps are exhausted.

## Migrations

The initial V1 schema was version 1. The current 2026-11-21 working tree is version 21; Windows build68 is version21, while Android build67 remains version20. Every future schema change must increment the version, provide forward migration tests, and preserve soft-deleted data until retention policy is explicit.


## Local-only household finance (schema21, Windows build68)

Six additive tables hold household accounts, categories, plans, entries, debts and fixed schedules. Values use integer minor units (CNY); booked dates are local calendar text rather than timestamps. Repository transactions validate references, loan principal, linked refunds, monthly budget uniqueness and recurring occurrence keys.

These tables are deliberately absent from sync schema/triggers/outbox and ordinary business exports. The existing whole-SQLite desktop backup snapshot includes them; real isolated backup/restore and v20 upgrade preserving old focus data are tested. Android/iOS cannot open the feature. Current-source validation does not imply inclusion in build67 or compatibility of an upgraded database with that older binary. See [implementation and verification](../release/family_finance_20261121.md).
