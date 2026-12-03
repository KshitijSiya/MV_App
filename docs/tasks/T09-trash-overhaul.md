# T09 — Trash overhaul

**Branch:** `task/t09-trash` · **Depends on:** T08 · **Before starting:** the owner runs a backup (`tools/backup`).

## Goal
Make Trash correct and complete:
- **festivals, receipts and collections**, each restorable
- items can't be restored into a deleted festival
- permanent delete removes **everything** underneath
- items older than **30 days** are purged automatically

## Background
- Today Trash (`admin_panel_screen.dart` `_buildTrashTab` ~573, restore ~170, permanent delete ~202) lists **only receipts**. It uses `getAllDeletedFestivalBillsStream` (`finance_service.dart` ~772), which runs **one query per festival**.
- **Deleting a festival** (`FinanceService.deleteFestival` ~96) marks the festival and all its not-yet-deleted bills and funds `isDeleted`. Those receipts then appear in Trash mixed with individually deleted ones.
  - Restoring one brings it back **inside a deleted festival**: invisible in any festival, yet **counted in the dashboard's yearly total** (which checks only the item's own `isDeleted`).
- There's no way to restore a festival or a collection. Deleted collections are hidden forever.
- **Permanent delete** (`permanentlyDeleteFestivalBill` ~758) deletes only the bill document. Its `logs` subcollection stays behind, because Firestore doesn't cascade.
- There's no purge, so deleted items pile up forever. A deleted "Kojagiri Pournima" festival doc has sat there since Oct 2026 and doesn't appear in Trash (it had no receipts).
- `deleteFestival` uses a single batch. Over about 500 operations it would fail.

## Decisions that apply
D21–D24 (Trash shape, restore rules, cascade, 30-day purge by the Admin app) · D8 (collections like receipts) · CONVENTIONS §4, §5 · D3 (Admin only).

## Data changes
On every soft delete, set:
- `isDeleted: true`
- `deletedAt`: server time
- `deletedBy`: username
- `deleteReason: 'individual'` for single items, `'festival'` for items deleted along with their festival

On restore, clear these fields and write a `restored` log (T04 methods).

## Steps
1. **Deleting:**
   - Receipt or collection delete (T04 methods) sets the fields above with `deleteReason: 'individual'`.
   - `deleteFestival`: festival gets `isDeleted`, `deletedAt`, `deletedBy`. For every child bill/fund **not already deleted**, set `isDeleted`, `deletedAt`, `deletedBy`, `deleteReason: 'festival'`.
   - Notes, to-dos and memories are not soft-deleted; they're simply hidden because the festival is.
   - Chunk the batches at ≤ 450 operations, and run them through safe-save (fully online). If a chunk fails, show an error. The operation can be re-run safely: already-deleted items are skipped.
2. **Trash queries** (Admin only, created once):
   - deleted festivals: `festivals.where('isDeleted', ==, true)`
   - deleted receipts: `collectionGroup('bills').where('isDeleted', ==, true)`
   - deleted collections: `collectionGroup('funds').where('isDeleted', ==, true)`

   Replace `getAllDeletedFestivalBillsStream`. Add any indexes Firestore asks for to `firestore.indexes.json`.
3. **Trash UI** (Admin Management → Trash tab) with three sections or sub-tabs: **Festivals**, **Receipts**, **Collections**.
   - A festival row shows the name, year, "N receipts · M collections" (items deleted with it), "Deleted by X on date", "**Deletes in N days**", and **Restore** / **Delete forever**.
   - Receipts and Collections list only `deleteReason == 'individual'` items. Items deleted with a festival are not listed separately.
   - Each row shows the festival name (look up once and cache; no per-row reads that repeat), amount, deleted by and date, and "Deletes in N days".
   - If the item's **festival is deleted**, Restore is disabled with the text "Restore <festival name> first". Delete forever is still allowed.
   - Empty-state texts updated ("Deleted festivals, receipts and collections appear here for 30 days.").
4. **Restore:**
   - Festival: festival fields cleared, plus every child with `deleteReason == 'festival'` (chunked, with logs on bills/funds). Individually deleted children **stay deleted**.
   - Item: blocked if its festival is deleted (also check inside the service, not only the UI); otherwise clear the fields and write a `restored` log.
5. **Permanent delete** (Admin, confirmation dialog stating it can't be undone):
   - Receipt or collection: delete all docs in its `logs`, then the doc.
   - Festival: delete **everything under it**:
     - every bill and its logs
     - every fund and its logs
     - notes, todos, memories
     - festival `logs` (from T10, if present)
     - then the festival doc

     This includes individually deleted children. Chunked batches, with progress shown.
   - Put the recursive delete in one service function (`FinanceService.purgeFestival`, `purgeBill`, `purgeFund`), so the auto-purge reuses it.
   - Cloudinary photos are **not** deleted (D15).
6. **Automatic purge (30 days):** on app start, if the current user is **Admin**, read `app_config/maintenance`.
   - If `lastPurgeAt` is before today, run the purge in the background (no UI block):
     - query deleted festivals, bills and funds with `deletedAt < now − AppLimits.trashRetentionDays`
     - permanently delete them with the functions above (a festival's purge covers its children)
     - then set `lastPurgeAt` = server time
   - **Old deleted docs without `deletedAt`** (deleted before this change): on the first run, set `deletedAt = now` (and `deleteReason`: 'individual' for bills/funds of non-deleted festivals, 'festival' otherwise). They then get the full 30 days. The query for missing `deletedAt` can be `isDeleted == true` and a check in code; these are few.
   - Add the needed composite indexes (for example collection group `bills`: `isDeleted` + `deletedAt`; `funds` the same; `festivals`: `isDeleted` + `deletedAt`) to `firestore.indexes.json`.
   - Failures are logged quietly and retried the next day.
7. **Totals safety:** the dashboard yearly totals ignore bills/funds whose festival is deleted (cheap: the festival list for the year is already loaded; filter by its ids).
8. Update ARCHITECTURE §1/§3 and the ROADMAP.

## User actions
- Before starting: run `tools/backup`.
- After merging, if new indexes were added: `firebase deploy --only firestore:indexes` (answer **No** to deleting others).

## Verification (use a **test festival** in a test year; never real data)
1. Create test festival F with 3 receipts (R1–R3) and 2 collections (C1–C2).
2. Delete R1 individually. Trash → Receipts shows R1 ("Deletes in 30 days").
3. Delete F. Trash → Festivals shows F ("2 receipts · 2 collections"). R2, R3, C1, C2 are **not** listed separately. R1 is still listed, and its Restore says "Restore F first".
4. Restore F: F, R2, R3, C1, C2 come back with "restored" logs. R1 is still in Trash and can now be restored.
5. Delete F again and **Delete forever**: in the console, F and every subcollection doc (bills, funds, all logs, notes, todos, memories), including R1, are gone.
6. Purge: set a test item's `deletedAt` to 31 days ago in the console, set `lastPurgeAt` to yesterday, reopen the app as Admin: the item is gone and `lastPurgeAt` is today. Opening as Member or Viewer never purges.
7. The old deleted Kojagiri festival appears in Trash after the first Admin run, with 30 days.
8. Dashboard totals never include items of a deleted festival.
9. `flutter analyze` clean; builds pass.

## Done when
Trash covers festivals, receipts and collections with the agreed restore rules, permanent delete leaves nothing behind, the 30-day purge runs from the Admin app, and the docs and indexes are updated.
