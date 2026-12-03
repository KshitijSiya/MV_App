# T12 — Firestore security rules

**Branch:** `task/t12-rules` · **Depends on:** T11 · **Before starting:** the owner runs a backup. **Do not publish the rules in this task**; T13 publishes them after the forced app update.

## Goal
Write and fully test `firestore.rules`, so the **database itself** enforces every permission the app shows. Any signed-in user can read (owner decision). Writes are allowed only by role, ownership, time window and lock state.

## Background
- Live rules (identical to `firestore.rules` in the repo since Sep 2026): `app_config` and `usernames` are publicly readable and writable by any signed-in user; **everything else is read/write for any signed-in user.**

  Anyone can sign up on the public website and, by calling Firestore directly (the web config is public), could:
  - set their own `role` to Admin
  - change `app_config/settings.update_url`, pointing everyone's update button at a malicious APK
  - edit or delete any money record **and its logs**
- **Earlier attempts broke the app** because they:
  - covered only old v2 collections, with a "deny everything else" default, which blocked `festivals/**`, hub data, `usernames` and `app_config`
  - had no collection-group rule (`/{path=**}/bills/{id}`), so the dashboard query failed
  - made logs `write: if false` while the app writes logs itself, so the receipt saved but the log failed and "Failed to save" appeared
  - let users write their own `users` doc **including `role`**
  - had no rule for the admin-transfer batch (it writes two other users' roles)

  This task must avoid all of those.
- By now the data shape is final: server timestamps (T04), transactions (T05), to-do item map + memory slots (T07), `nameLower` (T08), delete fields + maintenance doc (T09), lock fields + festival logs (T10).

## Decisions that apply
D1 (reads by any signed-in user; **no email-verification requirement**) · D2 (writes locked by role) · D3 (single Admin, offer/accept transfer) · D4 (usernames unique and renamable: create-own/delete-own) · D5 (Member 5-minute window, enforced with **server time**) · D6 (hub creator 1 hour) · D25–D27 (locks freeze the whole festival; Admin-only lock/unlock) · D31 (memories slot1/slot2) · D38 (write once now, publish in T13).

## Rules to write (match the app exactly; check each against the current code)
Helpers:
- `signedIn()`
- `me()` = `get(/databases/$(database)/documents/users/$(request.auth.uid)).data`
- `role()`, `isAdmin()`, `canWrite()` (Member | Admin)
- `isOwner(field)` = `resource.data[field] == request.auth.uid`
- `within(ts, dur)` = `request.time < ts + dur`
- `festival(fid)` = get of the festival doc
- `festivalLocked(fid)`: `isLocked == true` OR `request.time > max(lastActivityAt, unlockedAt) + 30d` (same logic as the app; if `max` is awkward, express it with two conditions)
- `onlyChanged(keys)` = `request.resource.data.diff(resource.data).affectedKeys().hasOnly(keys)`

Each `get()` costs one read; keep them to the minimum needed.

**`users/{uid}`**
- read: signedIn
- create: `request.auth.uid == uid` and `request.resource.data.role == 'Viewer'`
- update by self: anything **except** `role` (and `uid`, `email`, `createdAt` unchanged)
- update by Admin: `role` changes on others, but never to `Admin` directly (Admin only moves via transfer)
- transfer accept (the batch from `UserService.acceptAdminTransfer`):
  - the caller is `app_config/admin_transfer.toUid`
  - they set their own role to Admin and the `fromUid` user's role to Member
  - and the transfer doc is deleted in the same batch (`getAfter`/`existsAfter`)
- delete: none

**`usernames/{name}`**
- read: anyone (needed before sign-up)
- create: signedIn, `request.resource.data.uid == request.auth.uid`, doc doesn't exist
- delete: owner (`resource.data.uid == request.auth.uid`) or Admin
- update: none (renaming = create new + delete old)

**`app_config/{doc}`**
- read: anyone (update checker and APK link before login)
- `settings`, `maintenance`: write Admin only
- `admin_transfer`:
  - create by Admin with `fromUid == request.auth.uid`
  - delete by Admin or by `resource.data.toUid == request.auth.uid` (decline)
  - delete inside the accept batch (above)
  - no update

**`festivals/{fid}`**
- read: signedIn
- create/update/delete: Admin, except `lastActivityAt`, which any `canWrite()` user may update together with a child write (allow an update touching only `lastActivityAt` for canWrite)
- updates other than lock/unlock/pin/rename are blocked while locked
- lock/unlock fields are Admin only

**`festivals/{fid}/logs/{id}`**
- read: signedIn
- create: Admin, `changedBy == request.auth.uid`
- delete: Admin (purge)
- update: none

**`festivals/{fid}/bills/{bid}`** and **`festivals/{fid}/funds/{cid}`**
- read: signedIn
- create:
  - `canWrite()`, festival not locked
  - `createdBy == request.auth.uid`, `createdAt == request.time`
  - amount is an int (bills `totalAmount` > 0; funds `amount` ≠ 0, within 7 digits)
- update/soft-delete/restore:
  - festival not locked
  - `createdBy`/`createdAt` unchanged
  - and either Admin, or (Member and `resource.data.createdBy == request.auth.uid` and `within(resource.data.createdAt, duration.value(5,'m'))`)
- settle reimbursement: Admin, or the creator Member at any time, changing only `isReimbursement` (true→false), `updatedAt`, `lastEditedBy`
- restore (`isDeleted` true→false): Admin only (Trash)
- hard delete: Admin (purge)

**`…/bills/{bid}/logs/{id}`, `…/funds/{cid}/logs/{id}`**
- read: signedIn
- create: `canWrite()`, `changedBy == request.auth.uid`, `timestamp == request.time`, festival not locked
- delete: Admin
- update: none

**Collection-group reads**
- `match /{path=**}/bills/{bid}` and `match /{path=**}/funds/{fid}`: `allow read: if signedIn()`

**Hub: `festivals/{fid}/notes|todos/{id}`**
- read: signedIn
- create: `canWrite()`, `createdBy == request.auth.uid`, not locked
- update/delete: not locked and (Admin or (creator and `within(createdAt, 1h)`))
- to-dos: additionally any `canWrite()` user may update **only** `items.*.isDone` / `items.*.completedByName` (ticking; check with `affectedKeys().hasOnly(['items'])` plus a diff of the items map if practical; otherwise allow `items` changes for canWrite and document the limit)

**`festivals/{fid}/memories/{slot}`**
- read: signedIn
- `slot in ['slot1','slot2']`
- create: `canWrite()`, not locked, doesn't exist
- delete: not locked and (Admin or creator within 1 h, matching the current app)

**`vendors/{id}`**
- read: signedIn
- create: `canWrite()`, `createdBy == request.auth.uid`
- update/delete: Admin or creator within 1 h

**`member_contacts/{id}`**
- read: signedIn
- write: Admin (matches the member directory)

**Default:** deny everything else.

## Steps
1. Re-read the current code for every write path (services after T02–T11) and list them in a table: path, who, which fields. **Make the rules match the app exactly.** If the app allows something these notes don't mention, ask the owner.
2. Write `firestore.rules` with the helpers, and comments explaining each block in plain language.
3. **Audit existing data** with a small script (`tools/rules-tests/audit.js`, using `MV_SA_KEY`). Find docs that would block legitimate future updates (for example bills missing `createdBy`/`createdAt`, festivals missing `lastActivityAt` before the T10 backfill, old fund docs without `createdBy`). Report them; fix through a backfill script with `--confirm` if needed.
4. **Tests:** `tools/rules-tests/` with `@firebase/rules-unit-testing` + the Firestore emulator. Cover a matrix of **Admin / Member / Viewer / signed-out / another Member** × every path and action above, including:
   - Viewer can't create anything
   - Member can edit their own receipt at 4 min, not at 6 min (use a fixed `createdAt` relative to the emulator time)
   - Member can't edit another's
   - nobody can set their own role to Admin
   - only the named recipient can accept a transfer, and only in the full batch
   - `app_config/settings` is Admin-only
   - usernames can't be overwritten; create-own/delete-own works
   - locked festival: nothing inside can be written, even by Admin, until unlock
   - collection-group dashboard query allowed
   - memories only `slot1`/`slot2`
   - logs can't be edited
   - purge (hard delete) Admin-only
   - sign-up flow (create user doc as Viewer + username) works
5. Also run the real app against the **emulator** with these rules (`firebase emulators:start --only firestore,auth`, pointing the app at the emulator in debug), and click through every screen as Admin, Member and Viewer. No unexpected permission errors.
6. Document in `tools/rules-tests/README.md` how to run the tests. Update CONVENTIONS §13 if anything changed.

## User actions
- Install **Java (JDK 17+)** if the emulator needs it, and the Firebase CLI (already used for hosting).
- Optional: paste the rules into the console's **Rules Playground** and try a few cases. **Don't click Publish** (publishing happens in T13).

## Verification
- All rule tests pass. The emulator click-through as 3 roles shows no permission errors in normal use, and the expected "You don't have permission" for blocked actions.
- The audit script reports no blocking data (or the backfill is done).
- `firestore.rules` is committed but **not deployed**.

## Done when
The rules cover every collection, match the app exactly, pass the full test matrix and the emulator click-through, and are ready for T13 to publish.
