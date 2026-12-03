# T04 — Server time & atomic logs

**Branch:** `task/t04-time-logs` · **Depends on:** T03

## Goal
1. Every stored time comes from Firebase's server, not the phone clock.
2. Every money change and its log entry are saved **together**: both happen or neither does.
3. Collections get a "created" log and a **View log** option, like receipts.
4. Every change inside a festival updates `festival.lastActivityAt` (needed for auto-lock in T10).

## Background
- Times are stored with `DateTime.now()` / `Timestamp.fromDate(DateTime.now())` everywhere. Examples:
  - `FinanceService.addFestivalBill` (`finance_service.dart` ~564)
  - `updateFestivalBill` (~609)
  - `deleteFestivalBill` (~653)
  - `markFestivalBillReimbursed` (~682)
  - `restoreFestivalBill` (~728)
  - `addFestivalFund` (~819)
  - `deleteFestivalFund` (~882)
  - `addFestival`
  - `HubService` notes/to-dos/vendors/memories/member contacts
  - user creation in `AuthService.signUpWithEmailAndPassword`

  A phone with the wrong time produces wrong log times and a strange 5-minute window.
- Logs are written **after** the main write, as a second `await` (for example `docRef.set(...)` then `docRef.collection('logs').add(...)`). If the app closes or the network drops in between, the change exists with no log.
- Collections (`festivals/{id}/funds`):
  - **adding is not logged**
  - deleting is logged, under `funds/{id}/logs`
  - there's no way to view these logs
  - `festival_hub_screen.dart` passes `currentUser.email` as the username (~177 and ~219); it should be the username
- The receipt log screen is `bill_log_screen.dart` (opened from `bill_details_screen.dart:42`), using `FinanceService.getFestivalBillLogsStream`.

## Decisions that apply
CONVENTIONS §4, §6 · D8 (collections like receipts) · D10 (who/what/when only) · D26 (activity = any change inside the festival).

## Steps
1. **Server timestamps.** In every write, use `FieldValue.serverTimestamp()` for `createdAt`, `updatedAt`, `deletedAt`, log `timestamp`, `lastActivityAt`.
   - Models must not put `Timestamp.fromDate(createdAt)` in update maps. On **update**, never rewrite `createdAt`/`createdBy`: update only the changed fields.
   - `FestivalBillModel.toMap()` is used for updates today and rewrites everything; split it into create and update maps.
   - **Reading:** make every `fromFirestore` tolerate `null` timestamps (pending server value). Use `doc.data()` with `serverTimestamps: ServerTimestampBehavior.estimate` where streams are read, or fall back to `DateTime.now()` for display only.
   - Covers: festivals, bills, funds, logs, notes, to-do groups, to-do item `createdAt` (inside the group map), vendors, member contacts, memories, `users.createdAt` on sign-up, `usernames.createdAt`, the admin transfer `timestamp`.
2. **Atomic money writes.** Rewrite these `FinanceService` methods to use one `WriteBatch` (T05 turns them into transactions via safe-save; write them so the batch-building logic can be reused in a transaction, for example a function that takes a `Transaction` or `WriteBatch`-like writer):
   - receipts: add, edit, delete (soft), settle reimbursement, restore
   - collections: add (**new 'created' log**), delete (soft), restore (used by Trash in T09; add the method now)
   - each batch includes: the main doc write, the log doc (`logs/{autoId}`: `action`, `changedBy`, `changedByUsername` from the CurrentUser provider, `timestamp` server), and `festivals/{id}.lastActivityAt` = server time
3. **lastActivityAt for hub writes too:** notes add/edit/delete, to-do group add/rename/delete, item add/tick/remove, memory add/delete all update `festivals/{id}.lastActivityAt` in the same batch. Vendors and member contacts are global, so they don't count.
4. **Collection View log:**
   - Generalise `bill_log_screen.dart` into a log screen that takes a `DocumentReference` (or festivalId + kind + id) and a title. Rename it if sensible, for example `entry_log_screen.dart`, and keep the receipt entry point working.
   - Add `getFestivalFundLogsStream` (or a generic `getLogsStream(ref)`).
   - In the Collections list ⋮ menu (`festival_hub_screen.dart` `_buildCollectionsTab` ~451-530), add **View log** for **everyone** who can see the list. Show the menu even when Delete isn't allowed (Viewer sees only View log).
   - Log action labels: created → "Added", deleted → "Deleted", restored → "Restored", edited → "Edited", reimbursement_settled → "Marked as paid", lock/unlock (T10).
5. Pass **username, not email** everywhere logs are written.
6. Update ARCHITECTURE (fund logs now include 'created'; `lastActivityAt` live).

## Verification
- Set a phone's clock 2 hours wrong. Add a receipt. In the console, `createdAt` and the log `timestamp` show the **real** time.
- Add, edit, settle and delete a receipt on a test festival: each shows exactly one matching log entry with the username.
- Add and delete a collection: View log shows "Added" and "Deleted" with the username. Viewer can open View log but can't delete.
- Festival doc `lastActivityAt` changes after each receipt/collection/note/to-do/memory change, and **not** after a vendor or member-contact change.
- Old documents (with client timestamps) still display correctly.
- `flutter analyze` clean; web + APK builds.

## Done when
No stored time uses the phone clock, all money changes are atomic with their logs, collections have created logs + View log, and `lastActivityAt` is maintained.
