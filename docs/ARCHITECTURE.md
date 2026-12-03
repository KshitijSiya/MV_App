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
app_config/maintenance                  # [T09] lastPurgeAt (once-a-day auto purge)

festivals/{festivalId}
  id, name, year, type ('simple'|'advanced'), iconName, isPinned, isDeleted,
  createdBy, createdAt,
  startDate, endDate                    # [T06] no longer written; ignored when reading
  nameLower                             # [T08] for "same festival in other years"
  deletedAt, deletedBy                  # [T09]
  lastActivityAt                        # server time; set at creation and in the same batch as every add/edit/delete/restore
                                        # of receipts, collections, notes, to-dos and memories (not vendors or member contacts)
  isLocked, lockedAt, lockedBy, unlockedAt   # [T10]

  festivals/{id}/logs/{logId}           # [T10] lock/unlock events (action, changedBy, changedByUsername, reason, timestamp)

  festivals/{id}/bills/{billId}         # receipts
    id, festivalId, title, totalAmount (int ₹), receiptDate, description, createdBy,
    receiptUrl (Cloudinary), storagePath (legacy, null), imageUrl (legacy), isDeleted, year,
    createdAt, updatedAt, lastEditedBy, paidBy, isReimbursement (true = "To Be Paid"),
    deletedBy, deletedAt, deleteReason ('individual'|'festival')   # deleteReason [T09]
    festivals/{id}/bills/{billId}/logs/{logId}
      action ('created'|'edited'|'deleted'|'restored'|'reimbursement_settled'),
      changedBy, changedByUsername, timestamp

  festivals/{id}/funds/{fundId}         # "Collections" in the UI (money in; negative = refund)
    id, festivalId, amount (int ₹), dateReceived, year, createdBy, isDeleted,
    createdAt, updatedAt, lastEditedBy, receivedFrom, handledBy,
    deletedAt, deletedBy,               # soft delete (server time, username)
    deleteReason                        # [T09]
    festivals/{id}/funds/{fundId}/logs/{logId}   # 'created', 'deleted', 'restored' (same shape as receipt logs)

  festivals/{id}/notes/{noteId}         # title, content, createdBy, creatorName, createdAt, updatedAt
  festivals/{id}/todos/{groupId}        # title, createdBy, creatorName, createdAt,
                                        # items: ARRAY of {text,isDone,createdBy,creatorName,completedByName,createdAt}
                                        # [T07] items becomes a MAP keyed by item id, with an `order` field
  festivals/{id}/memories/{memoryId}    # imageUrl, caption, createdBy, creatorName, createdAt
                                        # [T07] fixed ids: slot1, slot2

vendors/{vendorId}                      # global vendor directory: name, phone, notes, createdBy, creatorName, createdAt
member_contacts/{id}                    # committee/resident directory (Admin edits):
                                        # name, phone, designation, createdBy, createdAt, linkedUid, linkedUsername, linkedEmail
```

Old v2 collections (`bill_categories`, top-level `funds`, `bill_logs`, `shopping_list_categories`) are deleted from the database, and their code is gone. The `usernames` registry is written at sign-up only (usernames cannot be changed); there is no sync on app start.

### Indexes
- Kept in the console: **`bills` collection-group (isDeleted ↑, year ↑)**.
- The four old v2 indexes were deleted by the owner (Dec 2026).
- **[T08]** `firestore.indexes.json` becomes the source of truth. It adds `funds` collection-group (isDeleted, year), and the T09 purge indexes.

### Times and atomic writes (from T04)
- Every stored time (`createdAt`, `updatedAt`, `deletedAt`, log `timestamp`, `lastActivityAt`, sign-up times, the admin-transfer `timestamp`) is `FieldValue.serverTimestamp()`. Models read times with `readTime` (`core/utils/firestore_time.dart`): a pending server time shows as "now" until the server value arrives.
  - Exception until T07: to-do **item** `createdAt` inside the `items` array (Firestore can't put server times in arrays).
  - User-chosen dates (`receiptDate`, `dateReceived`) and festival `startDate`/`endDate` stay normal dates.
- Every money change is **one batch**: the change, its log entry and `festivals/{id}.lastActivityAt` (`FinanceService.queue*` methods + `core/services/firestore_writer.dart`). The `queue*` methods take a `FirestoreWriter`, so T05 can run them in a transaction.
- Receipt edits write only the changed fields (`toUpdateMap`); `createdAt`/`createdBy` are never rewritten.

## 2. Screens and who owns what
| Screen / file | What it does |
|---|---|
| `main.dart` | Firebase init (App Check debug provider on mobile only), themes, web frame (max width 600), `UpdateChecker` → `AuthGate`. Registers `ThemeProvider` and `CurrentUserProvider` |
| `core/providers/current_user_provider.dart` | Follows sign-in; opens **one** listener on `users/{uid}`; exposes uid, username, email, role, createdAt, `isLoaded`, `isAdmin`, `canWrite`. Every screen reads the role from here |
| `core/widgets/update_checker.dart` + `core/services/update_service.dart` | Reads `app_config/settings`; soft or forced update prompt |
| `features/auth/auth_gate.dart` | Not signed in → Login; signed in but unverified → VerifyEmail; else MainShell |
| `features/shell/screens/main_shell.dart` | Listens to `app_config/admin_transfer` and shows the accept/decline dialog to the named user; body = Dashboard |
| `features/finance/screens/dashboard_screen.dart` | Year picker, yearly budget card, festival list (pin, rename, delete, auto-open pinned), add/clone festival (Admin), export PDF/CSV, Android-app banner |
| `features/finance/screens/festival_hub_screen.dart` | One festival: Finance tab (budget card, Add Receipt, Add Fund/Refund, Expenses/Collections lists, delete collection) + Hub tab (+ Schedule tab for `type == 'advanced'`, kept as a future skeleton) |
| `add_bill_screen` / `edit_bill_screen` / `bill_details_screen` | Receipt add / edit / view (delete, settle reimbursement, View log) |
| `entry_log_screen` | Log list for a receipt or a collection (`EntryLogScreen.receipt` / `.collection`); opened from receipt details and the Collections ⋮ menu (View log for everyone) |
| `features/hub/screens/hub_tab.dart` | To-Do, Notes, Vendors, Memories sections inside a festival |
| `features/hub/screens/global_vendors_screen.dart` | Global vendor directory (import from phone contacts on Android) |
| `features/hub/screens/member_directory_screen.dart` | Committee & member contacts (Admin edits; optional link to a user account) |
| `features/admin/screens/admin_panel_screen.dart` | Users tab (roles, ownership transfer) + Trash tab (deleted receipts: restore, permanent delete) |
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

### Delete → Trash → restore or purge (v3.9 target, T09)
- **Delete a receipt or collection:** `isDeleted` + `deletedAt/By` + `deleteReason:'individual'` + log 'deleted', in one batch.
- **Delete a festival (Admin):** festival `isDeleted` + `deletedAt/By`. Every child not already deleted gets `isDeleted` + `deleteReason:'festival'`. Chunked batches.
- **Trash (Admin):** sections Festivals / Receipts / Collections.
  - Restoring an item is blocked while its festival is deleted.
  - Restoring a festival restores the festival and its `festival`-reason children.
- **Permanent delete:** the item and its logs; or a festival with everything under it.
- **Auto-purge:** when the Admin's app starts, at most once a day (`app_config/maintenance.lastPurgeAt`), items deleted over 30 days ago are permanently deleted.

### Lock (v3.9 target, T10)
- **Effective lock** = `isLocked` OR `max(lastActivityAt, unlockedAt)` older than 30 days.
- **Lock (Admin):** summary dialog, warns about unsettled money, sets `isLocked` + festival log.
- **Unlock (Admin):** type the festival's name + a reason → `isLocked:false`, `unlockedAt` + festival log.
- While locked, every write inside the festival is blocked, both in the UI and (T12) in the rules.

### Admin transfer (exists)
1. The Admin picks a Member → writes `app_config/admin_transfer`.
2. The named user sees a dialog in `MainShell`. Accept → one batch: new Admin role, old Admin becomes Member, offer deleted. Decline or cancel → the offer is deleted.

### Offline (v3.9 target, T05)
- The Firestore device cache shows the last-seen data. The website gets its cache in T05.
- An offline banner appears, and write buttons are disabled.
- Photos come from the image cache if viewed before.

## 4. External services
- **Cloudinary:** unsigned preset `mv_app_preset`, cloud `dfvst2rac`. Upload only; URLs are stored in Firestore. `StorageService.getOptimizedImageUrl` adds `f_auto,q_auto,w_<max>,c_limit`.
- **Firebase Hosting:** `firebase deploy --only hosting` publishes `build/web`. SPA rewrite to `/index.html`.
- **APK distribution:** shared over WhatsApp / the `update_url` in `app_config/settings`.
