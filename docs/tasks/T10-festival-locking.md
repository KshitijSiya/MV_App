# T10 — Festival locking

**Branch:** `task/t10-locking` · **Depends on:** T09

## Goal
Once a festival is over, its records become the final, read-only account:
- the Admin can lock it manually
- it locks itself after **30 days without any activity**
- unlocking is possible but deliberate (Admin only, with a reason, logged)

## Background
- In the original paper process, the committee hands every receipt to management and returns leftover money. After that the account is final. The app had no "final" state: anyone allowed could still add or delete months later.
- T04 added `festivals/{id}.lastActivityAt`, updated by any change inside the festival (receipts, collections, settle, notes, to-dos, memories).
- `festival_hub_screen.dart` already has a hook: `const isReadOnly = false;` (~544), passed into the Expenses and Collections tabs and `BillDetailsScreen(isReadOnly)`. Use and extend it.
- Admin festival menu: `festival_hub_screen.dart` ~606-640 (rename/delete) and the dashboard card menu (`dashboard_screen.dart` ~1041-1060, pin).
- Safe-save has `FestivalLockedException` (T03).

## Decisions that apply
D25 (Admin-only; deliberate unlock: type the name + reason; logged) · D26 (auto-lock after 30 days of **no activity of any kind** inside the festival; not by calendar) · D27 (**whole festival** frozen for everyone incl. Admin; export allowed) · D28 (auto-lock even if unsettled; lock icon for all, "₹X unsettled" for Admin only; manual lock warns but allows) · D29 (no PDF step).

## Data
- `festivals/{id}`: `isLocked` (bool), `lockedAt` (server), `lockedBy` (username), `unlockedAt` (server, set on unlock), `lastActivityAt` (from T04).
- `festivals/{id}/logs/{autoId}`: `action` ('locked' | 'unlocked'), `changedBy`, `changedByUsername`, `reason` (unlock only), `timestamp` (server).
- **Effective lock** (one function, for example `FestivalModel.isEffectivelyLocked(now)` or in a small `festival_lock.dart` util):
  `isLocked == true` OR `now − max(lastActivityAt, unlockedAt ?? 0) > AppLimits.autoLockInactivityDays`.
  - Auto-lock is **computed**, so no write is needed when it starts.
  - The Admin's **unlock** of an auto-locked festival sets `isLocked:false` and `unlockedAt = now`, which restarts the 30-day clock.

## Steps
1. **Model and util:** add the fields (nullable, tolerant of missing). Add the effective-lock function using `AppLimits.autoLockInactivityDays`.
2. **Backfill `lastActivityAt`** for existing festivals (they have none):
   - Script `tools/backfill/last_activity.js` (dry run / `--confirm`). For each festival, set it to the newest `createdAt`/`updatedAt`/`deletedAt` across its bills, funds, notes, todos and memories, else the festival's `createdAt`.
   - Until it's run, the app treats a missing `lastActivityAt` as "use `createdAt`".
   - Note for the owner: a festival whose last activity is more than 30 days old (for example Ganesh 2026) shows as **locked right after release**. That's expected; the Admin can unlock it deliberately if needed.
3. **Enforce in the UI** (everyone, Admin included). When effectively locked:
   - **hidden or disabled:** Add Receipt, Add Fund/Refund, receipt edit/delete/settle, collection delete, all Hub writes (add/edit/delete notes, to-do groups and items, ticking, memories add/delete)
   - **still allowed:** viewing, View log, export PDF/CSV, festival rename/pin (Admin)
   - **festival delete** is also blocked while locked (the Admin unlocks first)

   Show a banner at the top of the festival screen: "Locked — this festival's records are final." For the Admin, add: "Unlock" and, if unsettled, "₹X unsettled".
4. **Enforce in the services:** every write inside a festival (receipt, collection, hub) checks the festival's effective lock **inside the transaction** (read the festival doc) and throws `FestivalLockedException` → "This festival is locked". This protects screens that were already open.
5. **Manual lock (Admin):** festival ⋮ menu → "Lock festival".
   - Dialog shows the summary (Total Funds, Cash Spent, Cash Balance, To Be Paid, from `computeBudget`).
   - If Cash Balance ≠ 0 or To Be Paid > 0, show a warning ("₹X still unsettled. Lock anyway?").
   - Confirm → transaction: `isLocked:true`, `lockedAt`, `lockedBy`, plus a festival log 'locked'.
6. **Unlock (Admin):** "Unlock festival".
   - Dialog requires **typing the festival's exact name** and a **reason** (required, ≤ 100 chars).
   - Confirm → transaction: `isLocked:false`, `unlockedAt` = server time, plus a festival log 'unlocked' with the reason.
   - Works for manual and auto locks.
7. **Festival history:** Admin can open a "Festival log" (reuse the T04 log screen with the festival's `logs`) showing lock/unlock events with reasons.
8. **Dashboard card:**
   - a small lock icon on locked festivals, **for everyone**
   - **for the Admin only**, a subtle "₹X unsettled" chip when Cash Balance ≠ 0 or To Be Paid > 0. Use the already-loaded yearly bills/funds grouped by festival id; no extra reads.
9. Update ARCHITECTURE §1/§3, and the DECISIONS dates if anything was refined with the owner.

## Verification (test festival)
- Add a receipt → `lastActivityAt` updates. Set `lastActivityAt` to 31 days ago in the console → the festival shows locked for Viewer, Member and Admin. Every write control is hidden; export still works.
- With the festival screen open on another device, lock it there and try to save here: "This festival is locked", nothing written.
- Manual lock with a ₹500 balance shows the warning, and locks after confirming. Dashboard: everyone sees the lock icon; only the Admin sees "₹500 unsettled".
- Unlock needs the exact name + reason. The festival log shows both events. The 30-day clock restarts from the unlock.
- A festival with recent activity (under 30 days) stays unlocked.
- Run the backfill (dry run, then confirm) and check the values look right.
- `flutter analyze` clean; builds pass.

## User actions
- Run `node tools/backfill/last_activity.js` (dry run, then `--confirm`). This can wait until T13's release order; note it in the ROADMAP.

## Done when
Lock, unlock and auto-lock work as decided, writes are blocked in both the UI and the services, the badges show correctly, the backfill script exists, and docs are updated.
