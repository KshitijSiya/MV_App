# Architecture

This describes the app **as it is at v3.8**, plus the changes planned for v3.9, marked **[Txx]**.
When a task changes the layout or a flow, it updates this file.

## 1. Firestore layout

```
users/{uid}
  uid, email, username, role ('Admin'|'Member'|'Viewer'), createdAt, preferences{darkMode}

usernames/{usernameLowercase}           # uniqueness registry (publicly readable)
  uid, username, createdAt

app_config/settings                     # publicly readable
  latest_version, min_required_version, update_message, update_url
app_config/admin_transfer               # exists only while an ownership offer is pending
  fromUid, fromUsername, toUid, toUsername, timestamp
app_config/maintenance                  # lastPurgeAt (server time of the Admin app's last daily Trash purge, T09)

festivals/{festivalId}
  id, name, year, type ('simple'|'advanced'), iconName, isPinned, isDeleted,
  createdBy, createdAt,
  startDate, endDate                    # old festivals only: no longer written (T06, D17); read as optional, used nowhere
  nameLower                             # name trimmed + lower-cased; written on create, clone and rename (T08). Used to find
                                        # "same festival in other years" on the server. Old festivals: tools/backfill/name_lower.js
  deletedAt, deletedBy                  # while in Trash (server time, username; T09). Cleared on restore
  lastActivityAt                        # server time; set at creation and in the same transaction as every add/edit/delete/restore
                                        # of receipts, collections, notes, to-dos and memories (not vendors or member contacts).
                                        # Old festivals: tools/backfill/last_activity.js; until then the app uses createdAt
  isLocked, lockedAt, lockedBy          # manual lock by the Admin (T10): bool, server time, username. Missing = false
  unlockedAt                            # server time of the last unlock (T10); restarts the 30-day inactivity clock

  festivals/{id}/logs/{logId}           # festival events (T10): action 'locked' | 'unlocked', changedBy, changedByUsername,
                                        # reason (unlock only, ≤ 100 chars), timestamp

  festivals/{id}/bills/{billId}         # receipts
    id, festivalId, title, totalAmount (int ₹), receiptDate, description, createdBy,
    receiptUrl (Cloudinary), storagePath (legacy, null), imageUrl (legacy), isDeleted, year,
    createdAt, updatedAt, lastEditedBy, paidBy, isReimbursement (true = "To Be Paid"),
    deletedBy, deletedAt, deleteReason ('individual'|'festival')   # soft delete (T09); all three cleared on restore
    festivals/{id}/bills/{billId}/logs/{logId}
      action ('created'|'edited'|'deleted'|'restored'|'reimbursement_settled'),
      changedBy, changedByUsername, timestamp

  festivals/{id}/funds/{fundId}         # "Collections" in the UI (money in; negative = refund)
    id, festivalId, amount (int ₹), dateReceived, year, createdBy, isDeleted,
    createdAt, updatedAt, lastEditedBy, receivedFrom, handledBy,
    deletedAt, deletedBy,               # soft delete (server time, username)
    deleteReason ('individual'|'festival')   # T09; cleared on restore
    festivals/{id}/funds/{fundId}/logs/{logId}   # 'created', 'deleted', 'restored' (same shape as receipt logs)

  festivals/{id}/notes/{noteId}         # title, content, createdBy, creatorName, createdAt, updatedAt
  festivals/{id}/todos/{groupId}        # title, createdBy, creatorName, createdAt,
                                        # items: MAP keyed by item id (T07) →
                                        #   {text,isDone,createdBy,creatorName,completedByName,createdAt (server),order}
                                        # old groups may still hold an ARRAY: read as ids l0,l1… and converted
                                        # to the map on their first change (HubService._todoItemsWrite)
  festivals/{id}/memories/{slotN}       # imageUrl, caption, createdBy, creatorName, createdAt
                                        # fixed ids slot1, slot2 (T07, D31); older auto-id docs still read and count

vendors/{vendorId}                      # global vendor directory: name, phone, notes, createdBy, creatorName, createdAt
member_contacts/{id}                    # committee/resident directory (Admin edits):
                                        # name, phone, designation, createdBy, createdAt, linkedUid, linkedUsername, linkedEmail
```

Old v2 collections (`bill_categories`, top-level `funds`, `bill_logs`, `shopping_list_categories`) are deleted from the database, and their code is gone. The `usernames` registry is written at sign-up only (usernames cannot be changed); there is no sync on app start. Sign-up claims the name in a transaction (T08): it reads `usernames/{lower}` and, if free, creates it and `users/{uid}` together; if taken, the new Auth account is deleted. The `users` collection is never scanned.

### Indexes
- **`firestore.indexes.json`** (repo root, linked from `firebase.json`) is the source of truth since T08. Deploy with `firebase deploy --only firestore:indexes` (answer **No** if asked to delete indexes not in the file).
- It holds:
  - `bills` and `funds` collection-group (isDeleted ↑, year ↑): the dashboard's yearly totals (T08).
  - `bills` and `funds` collection-group (isDeleted ↑, deletedAt ↑) and `festivals` (isDeleted ↑, deletedAt ↑): the 30-day purge (T09).
  - Field overrides on `bills.isDeleted` and `funds.isDeleted` adding a **collection-group** ascending index (the default ones kept): the Trash lists `collectionGroup('bills'|'funds').where('isDeleted', ==, true)` (T09). Collection-group single-field indexes aren't on by default.
- `festivals` where `nameLower ==` and `isDeleted ==` (same name in other years) uses equality filters only, so Firestore's automatic single-field indexes serve it; no composite index is listed. Add one only if a debug run shows a "requires an index" error.
- The four old v2 indexes were deleted by the owner (Dec 2026).

### Read costs (T08)
- Dashboard totals query `collectionGroup('bills'|'funds')` filtered on the server by `year` and `isDeleted`, so opening it costs reads for **this year** only.
- The dashboard keeps one festivals / funds / bills listener per selected year (`SharedStream`, `core/utils/shared_stream.dart`), shared by the list, the FAB and the budget card, and recreated only when the year changes. Export reuses them.
- No stream or one-shot read is created inside `build()`; screens keep them in state.
- Trash (T09) is three queries (deleted festivals, `bills` and `funds` collection groups), not one per festival. Festival names for items of live festivals are read once each and cached.

### Times and atomic writes (from T04)
- Every stored time (`createdAt`, `updatedAt`, `deletedAt`, log `timestamp`, `lastActivityAt`, sign-up times, the admin-transfer `timestamp`) is `FieldValue.serverTimestamp()`. Models read times with `readTime` (`core/utils/firestore_time.dart`): a pending server time shows as "now" until the server value arrives.
  - User-chosen dates (`receiptDate`, `dateReceived`) stay normal dates. `dateReceived` is picked in the collection/refund dialog (default today, no future; T06, D9).
- Every money change is **one transaction**: the festival lock check, the change, its log entry and `festivals/{id}.lastActivityAt` (`FinanceService.queue*` methods + `runFestivalWrite`). The `queue*` methods take a `FirestoreWriter` and add only the change and its log; `runFestivalWrite` (`features/finance/utils/festival_lock.dart`, T10) reads the festival, refuses if it is locked, runs them, and sets `lastActivityAt`.
- **Every write inside a festival** (receipts, collections, notes, to-dos, memories) goes through `runFestivalWrite`, so a screen opened before someone locked the festival still can't write ("This festival is locked.", T10).
- **Every app write is a transaction** (from T05): `commitWrites(firestore, (w) {...})` for write-only saves, `runWriteTransaction(firestore, (tx, w) async {...})` when the save reads first (`tx.get` before any write). Queries can't run inside a transaction, so a save that needs a query (pin, delete festival) reads it from the server first. Exceptions: sign-up (Auth, then one transaction claiming the username, T08) and the theme preference (`ThemeProvider`, harmless and idempotent if it syncs later).
- Receipt edits write only the changed fields (`toUpdateMap`); `createdAt`/`createdBy` are never rewritten.

## 2. Screens and who owns what
| Screen / file | What it does |
|---|---|
| `main.dart` | Firebase init (web: Firestore persistence on; App Check debug provider on mobile only), themes, web frame (max width 600), offline banner, `UpdateChecker` → `AuthGate`. Registers `ThemeProvider`, `CurrentUserProvider` and `ConnectivityProvider` |
| `core/providers/current_user_provider.dart` | Follows sign-in; opens **one** listener on `users/{uid}` (with metadata changes); exposes uid, username, email, role, createdAt, `isLoaded`, `isAdmin`, `canWrite`, `isFromCache`. Every screen reads the role from here |
| `core/providers/connectivity_provider.dart` | `isOffline` = no network (`connectivity_plus`) OR the user doc has been served from cache for 4 s (network but no server). UI only |
| `core/widgets/offline_banner.dart`, `online_only.dart` | The offline banner (in `MaterialApp.builder`); `OnlineOnly` greys out a write control with a "Needs internet" tooltip, `isOfflineOf(context)` for menu items |
| `core/widgets/app_network_image.dart` | `AppNetworkImage`: every Cloudinary photo, through one `CacheManager` (30 days / 200 files) |
| `core/widgets/update_checker.dart` + `core/services/update_service.dart` | Reads `app_config/settings`; soft or forced update prompt |
| `features/auth/auth_gate.dart` | Not signed in → Login; signed in but unverified → VerifyEmail; else MainShell |
| `features/shell/screens/main_shell.dart` | Listens to `app_config/admin_transfer` and shows the accept/decline dialog to the named user; body = Dashboard |
| `features/finance/screens/dashboard/` (T11 split) | `dashboard_screen.dart`: year picker and the year's streams (created once per year), yearly budget card, FABs, Android-app banner. `festival_list.dart`: festival list (pinned on top, then oldest-created → newest, D16; auto-open pinned once per session). `festival_card.dart`: one card (lock icon, Admin's "₹X unsettled", Admin menu: edit, pin, delete). `festival_dialogs.dart`: add / edit (name + icon) / delete festival. `clone_festivals_dialog.dart`: clone from another year (Admin; name, icon and type only, one transaction, skipping names that already exist, D18). `export_dialog.dart`: export PDF/CSV + the open/share sheet |
| `features/finance/screens/festival/` (T11 split) | `festival_hub_screen.dart`: one festival, tabs, live festival doc, year switcher, Finance tab (budget card, Add Receipt, Add Fund/Refund). `expenses_tab.dart`, `collections_tab.dart` (delete collection, View log), `add_collection_dialog.dart`, `festival_admin_menu.dart` (Admin: rename, lock/unlock, Festival Log, delete; the "Locked" banner), `schedule_tab.dart` (Schedule tab for `type == 'advanced'`, kept as a future skeleton, D34) |
| `add_bill_screen` / `edit_bill_screen` / `bill_details_screen` | Receipt add / edit / view (delete, settle reimbursement, View log) |
| `entry_log_screen` | Log list for a receipt or a collection (`EntryLogScreen.receipt` / `.collection`); opened from receipt details and the Collections ⋮ menu (View log for everyone) |
| `features/hub/screens/hub/` (T11 split) | `hub_tab.dart`: the section switcher inside a festival; owns the four streams, the vendor search text and the memory upload (`MemoryUploader` mixin, so an upload survives switching sections). `todo_section.dart`, `notes_section.dart`, `vendors_section.dart`, `memories_section.dart`; shared pieces in `hub_section_helpers.dart` (empty state, add button, delete confirmation) |
| `features/hub/screens/global_vendors_screen.dart` | Global vendor directory (import from phone contacts on Android) |
| `features/hub/screens/member_directory_screen.dart` | Committee & member contacts (Admin edits; optional link to a user account). The add/edit dialog is `features/hub/widgets/member_contact_dialog.dart` |
| `features/admin/screens/admin_panel_screen.dart` | Users tab (roles, ownership transfer) + Trash tab |
| `features/admin/screens/trash_tab.dart` | Trash (T09): Festivals / Receipts / Collections sub-tabs, "Deletes in N days", Restore (blocked with "Restore <festival> first" while the festival is deleted), Delete forever (festival with a progress dialog) |
| `features/admin/services/trash_maintenance.dart` | The Admin app's daily background job (T09): backfills old deletes, purges items deleted over 30 days ago, sets `lastPurgeAt`. Started by `MainShell` |
| `features/more/screens/profile_screen.dart` | Profile, theme, links to Admin/directories, About + version, logout (resets pinned auto-open) |
| `features/finance/services/export_service.dart` | PDF (with receipt images) and CSV export per festival or year |

## 3. Main flows

### Add a receipt (v3.9 target)
1. The Member/Admin taps **Add Receipt**, picks a photo (shared picker: compress, 2 MB check) and fills title, amount, date, optional fields.
2. Safe-save checks the server is reachable. If not → "No internet", stop.
3. The photo uploads to Cloudinary `receipts/` and returns a `secure_url`.
4. Transaction:
   - create the `bills/{id}` (server `createdAt`/`updatedAt`)
   - create `bills/{id}/logs` 'created'
   - update `festival.lastActivityAt`
5. Success message → screen closes. Any failure → plain message, spinner stops, nothing queued.

### Add a collection or refund (v3.9 target)
Dialog with amount, refund switch, received from / refunded to, handled by, **date (default today)** → safe-save transaction:
- create `funds/{id}` (amount negative if refund)
- create `funds/{id}/logs` 'created'
- update `festival.lastActivityAt`

### Delete → Trash → restore or purge (T09, D21-D24)
- **Delete a receipt or collection:** `isDeleted` + `deletedAt/By` + `deleteReason:'individual'` + log 'deleted' + `lastActivityAt`, in one transaction.
- **Delete a festival** (`FinanceService.deleteFestival`): every receipt/collection not already deleted gets `isDeleted` + `deletedAt/By` + `deleteReason:'festival'` + log 'deleted'; then the festival gets `isDeleted` + `deletedAt/By`. Notes, to-dos and memories are untouched (hidden with the festival). Split by `commitInChunks` (≤ 450 writes per transaction), **festival doc last**, so a failed run can simply be repeated.
- **Trash (Admin):** Festivals / Receipts / Collections. A festival row shows the items deleted with it ("N receipts · M collections"). Receipts and Collections list only `individual` items (old items without a reason count as `festival` if their festival is deleted).
- **Restore an item** (`restoreFestivalBill/Fund`): one transaction that reads the festival and refuses while it is deleted ("Restore <name> first"); clears `deletedAt/By/Reason` + log 'restored' + `lastActivityAt`.
- **Restore a festival** (`restoreFestival`): its `festival`-reason children (log 'restored' each), then the festival doc last. Individually deleted items stay in Trash.
- **Permanent delete** (`purgeBill`, `purgeFund`, `purgeFestival`): logs first, then the item; for a festival, every bill/fund log, then all bills, funds (individually deleted ones too), notes, to-dos, memories and festival logs, then the festival doc. Chunked; children before parents so a failed run can be repeated. Cloudinary photos stay (D15).
- **Auto-purge** (`TrashMaintenance.runIfDue`, started by `MainShell` when the role loads as Admin; never for Members/Viewers): once per app run, and only if `app_config/maintenance.lastPurgeAt` is before today:
  1. Backfill old deletes: deleted festivals/bills/funds without `deletedAt` get it set to now (full 30 days); bills/funds without `deleteReason` get `festival` if their festival is deleted, else `individual`.
  2. Purge festivals, then bills and funds, with `deletedAt` older than 30 days. A `festival`-reason item whose festival is still in Trash waits for its festival.
  3. Set `lastPurgeAt` = server time. Any failure is logged quietly and retried next time.
- **Totals:** the dashboard yearly totals and the yearly export count only bills/funds whose festival is in the year's live festival list.

### Lock (T10, D25-D29)
- **Effective lock** (`isFestivalLocked` in `features/finance/utils/festival_lock.dart`; screens call `FestivalModel.isEffectivelyLocked()`, transactions `isFestivalDataLocked`) = `isLocked` OR `now − max(lastActivityAt ?? createdAt, unlockedAt)` > `AppLimits.autoLockInactivityDays` (30). Auto-lock is computed, never written.
- **Lock (Admin, festival settings menu):** dialog with the budget card; if `computeBudget(...).unsettled` > 0 (cash balance ≠ 0 or To Be Paid > 0) it warns "₹X still unsettled. Lock anyway?". One transaction: `isLocked:true`, `lockedAt`, `lockedBy` + festival log 'locked'. `lastActivityAt` is not touched.
- **Unlock (Admin, banner button or settings menu):** type the festival's exact name + a reason (required, ≤ 100) → one transaction: `isLocked:false`, `unlockedAt` + festival log 'unlocked' with the reason. Works for manual and auto locks; restarts the 30-day clock.
- **Festival Log (Admin, settings menu):** `EntryLogScreen.festival` over `festivals/{id}/logs`.
- **While locked** (everyone, the Admin included): the festival screen shows the banner "Locked — this festival's records are final." (Admin: Unlock, and "₹X unsettled" if any). Add Receipt / Add Fund, receipt edit/delete/settle, collection delete and every to-do/note/memory write are hidden. Viewing, View log, export, rename and pin still work; vendors are global and stay editable. Festival delete is hidden and refused by `deleteFestival`; restoring a receipt or collection from Trash into it is refused too.
- **Dashboard card:** lock icon for everyone; for the Admin only, "₹X unsettled" under the name of a locked festival, from the year's already-loaded receipts and collections (no extra reads).
- The festival screen listens to its festival doc, so a lock made on another device shows at once. Rules enforce it from T12.

### To-dos and memories (from T07)
- **To-dos (D30):** every change is a transaction that reads the group and writes only what changed: a tick sets `items.<id>.isDone` + `completedByName`; adding sets `items.<newId>` with `order` = max + 1; removing deletes `items.<id>`; renaming sets `title`. A whole-group tick sets every item. So two people changing different items never overwrite each other. No undo, no confirmation. The username comes from `CurrentUserProvider` (no reads per tick).
- **Memories (D31):** adding reads the slot docs (`slot1`, `slot2`) in a transaction and writes the first free one; full → "Memory limit reached (2 photos)." The limit is also checked (one server read) before picking and again before uploading, so a full festival uploads nothing. Deleting a memory deletes its slot doc, which frees it.

### Admin transfer (exists)
1. The Admin picks a Member → writes `app_config/admin_transfer` (a new offer replaces a pending one).
2. The named user sees a dialog in `MainShell`. Accept → one transaction (reads the offer first): new Admin role, old Admin becomes Member, offer deleted. Decline or cancel → the offer is deleted.

### Offline (from T05, D12, D13)
- **View offline:** the Firestore device cache shows the last-seen data. Android has it by default; the website turns it on in `main.dart` (`Settings(persistenceEnabled: true)`, IndexedDB). A second browser tab falls back to memory only (Firebase logs a warning; no crash).
- **Edit online:** `runSafeSave` first reads `app_config/settings` from the server (`isServerReachable`, 5 s). If that fails → "No internet. Connect and try again." and nothing is written. The save itself is a transaction with a 15 s limit; transactions are never queued, so a failed save can't upload later and cause a duplicate.
- Receipt/memory with a photo: check online → upload to Cloudinary (`runSafeUpload`, "Photo upload failed" on error) → transaction. If the transaction fails after the upload, the leftover photo is accepted (D15).
- While offline, a banner shows *"Offline — showing saved data. Adding and editing need internet."* and add/edit/delete/settle buttons are greyed out (`OnlineOnly`). Viewing, logs, export and navigation still work.
- Photos come from the image cache (`AppNetworkImage`) if viewed before; an unseen photo shows a "not available offline" placeholder. On web the browser's own HTTP cache is used.

### Security rules (T12; published in T13)
`firestore.rules` enforces every permission; tests in `tools/rules-tests` (emulator). In short:
- **Reads:** any signed-in user (D1, D2). `app_config` and `usernames` also before sign-in. Collection-group reads of `bills`/`funds` for the dashboard and Trash.
- **`users`:** create your own doc as `Viewer` only. Update yourself except `role`/`uid`/`email`/`createdAt`. Admin sets others Viewer ↔ Member (never Admin). Admin moves only through the accept transaction: the recipient named in `app_config/admin_transfer` sets themself Admin, the offering Admin to Member and deletes the offer, all checked against each other (`getAfter`/`existsAfter`). No deletes.
- **`usernames`:** create with your own uid (never overwrite), delete your own (or Admin). No updates.
- **`app_config`:** `settings`, `maintenance` Admin only. `admin_transfer`: Admin creates (or replaces) as `fromUid`; Admin or the recipient deletes.
- **`festivals`:** Admin creates, renames, pins, locks/unlocks (any time), deletes to Trash and edits (only while open), restores, and purges (Trash only). Members may update only `lastActivityAt` (server time) of an open festival, the side-write of every save inside it. Festival logs: Admin creates; never edited.
- **`bills`/`funds`:** create by Member/Admin in an open festival, as themself, server `createdAt`, whole-rupee amount (receipt > 0, collection ≠ 0, 7 digits). Member edits/soft-deletes their own within 5 minutes; the creator settles their own "To Be Paid" any time; Admin edits, restores and settles any time. Nothing changes in a locked festival (Admin included), except the purge job's `deletedAt`/`deleteReason` backfill on items already in Trash and restoring a festival from Trash. Permanent delete: Admin, items in Trash. Logs: as themself with server time, while open; never edited; Admin deletes (purge).
- **Hub:** notes/to-dos/memories need an open festival. Creator (Member) within 1 hour or the Admin edits/deletes. Any Member ticks to-dos (only `items` changes, no item added or removed; `items` must be a map, so v3.8 apps are refused, D37). Memories only as `slot1`/`slot2`, created when free, never edited. Vendors: creator within 1 hour or Admin; not locked with festivals. `member_contacts`: Admin.
- **Everything else is denied.**

The debug app can run against the local emulators with `--dart-define=USE_EMULATOR=true` (`main.dart`; ignored in release builds, and the web offline cache stays off then).

## 4. External services
- **Cloudinary:** unsigned preset `mv_app_preset`, cloud `dfvst2rac`. Upload only; URLs are stored in Firestore. `StorageService.getOptimizedImageUrl` adds `f_auto,q_auto,w_<max>,c_limit`.
- **Firebase Hosting:** `firebase deploy --only hosting` publishes `build/web`. SPA rewrite to `/index.html`.
- **APK distribution:** shared over WhatsApp / the `update_url` in `app_config/settings`.
