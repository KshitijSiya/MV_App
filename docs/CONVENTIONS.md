# Conventions — permanent rules for MV Sync

These rules apply to every change, now and in later versions. If a rule blocks something the user wants, ask the user; don't quietly break it. If a rule changes, update this file in the same commit.

Some rules depend on shared code that a later task builds. Those are marked *(from Txx)*. Before that task is ✅ in `ROADMAP.md`, follow the spirit of the rule with the code that exists.

---

## 1. Photos and compression
- **Receipts:** max 1280 × 1280 px, JPEG quality 80. **Memories:** max 1920 × 1920 px, quality 88.
- **Limit: 2 MB after compression, checked right after picking**, before the user fills in anything else. Message: *"Photo is too large (over 2 MB). Please pick a smaller one."*
- One shared picker widget handles camera/gallery, compression, the size check, preview and removing a photo. *(from T03: `lib/core/widgets/receipt_image_picker.dart`: `pickPhoto()` with an `ImagePreset`, and the `ReceiptImagePicker` widget)*
- Show Cloudinary photos only through the shared cached image widget, `AppNetworkImage` (`lib/core/widgets/app_network_image.dart`; `cached_network_image`, kept 30 days, at most 200 files). Ask Cloudinary for a sized version with `StorageService.getOptimizedImageUrl`. *(from T05)*
- Never upload originals. Never upload the same photo twice for one save.
- Photos are uploaded to Cloudinary **before** the Firestore save, as a **separate step** with `runSafeUpload` (its own longer timeout, `AppLimits.uploadTimeout`). The Firestore save starts only after the upload succeeded, so a slow upload can never time out a save that then completes in the background. If the save then fails, the leftover photo is accepted (it can't be deleted on the free plan; see FUTURE).
- The app never deletes Cloudinary photos.

## 2. Saving data (the safe-save helper) *(from T03; online-only from T05)*
Every create, update or delete goes through `runSafeSave` in `lib/core/services/safe_save.dart`. It:
1. **Checks the server is reachable** (a server-only read with a short timeout). If not, it stops immediately with *"No internet. Connect and try again."* and nothing is queued.
2. **Writes inside a Firestore transaction.** Transactions fail when offline instead of queuing, so a failed save never uploads hours later and causes duplicates. Services use `commitWrites` / `runWriteTransaction`; a save with no service method can use `runSafeTransaction(context, (tx) async {...})`. **Every write inside a festival** (receipts, collections, notes, to-dos, memories) uses `runFestivalWrite` (`lib/features/finance/utils/festival_lock.dart`): it reads the festival in the transaction, throws `FestivalLockedException` when it is locked, and sets `lastActivityAt` *(from T10)*. Screens hide write controls while `festival.isEffectivelyLocked()`; never compute the lock anywhere else.
3. **Times out after 15 s.**
4. **Always clears the loading state** in `finally`.
5. **Shows a plain message**, never raw error codes:
   - *No internet*
   - *You don't have permission to do this*
   - *This festival is locked*
   - *Something went wrong, please try again*

Also:
- Dialogs disable their buttons while saving and close only on success. Use `AsyncActionButton` (`lib/core/widgets/async_action_button.dart`) for the save button, or a loading flag reset in `finally`.
- To show a specific message from inside a save, throw `SafeSaveException('…')`; any other error gets one of the plain messages below.
- Validation messages appear for empty required fields. A button that silently does nothing is a bug.

## 3. Offline behaviour *(from T05)*
- **View offline, edit online.** Firestore's on-device cache stays on (Android by default; turned on for web in T05).
- While offline:
  - a banner shows *"Offline — showing saved data. Adding and editing need internet."*
  - all add, edit and delete buttons are disabled: wrap the control in `OnlineOnly` (`lib/core/widgets/online_only.dart`), or use `enabled: !isOfflineOf(context)` for a menu item
  - the online state comes from `ConnectivityProvider` (`lib/core/providers/connectivity_provider.dart`)
- No "download for offline" feature, and no offline write queue (see DECISIONS).

## 4. Logs (accountability)
- Every money action writes a log entry **in the same batch or transaction as the change**:
  - receipts: add, edit, delete, restore, settle
  - collections: add, delete, restore
  - festivals: lock, unlock (with the reason)
- A log entry is `{action, changedBy (uid), changedByUsername, timestamp (server)}`. Use the username, never the email.
- Logs are never edited. They're deleted only when their parent is permanently deleted.
- Logs record **who did which action and when**, not a before/after of each field (see DECISIONS).
- Log locations:
  - `festivals/{f}/bills/{b}/logs`
  - `festivals/{f}/funds/{c}/logs`
  - `festivals/{f}/logs` for festival-level events

## 5. Deleting, Trash and purging *(from T09)*
- **Soft delete only** from normal screens. Set:
  - `isDeleted: true`
  - `deletedAt`: server time
  - `deletedBy`: username
  - `deleteReason`: `individual`, or `festival` when the item was deleted along with its festival
- Trash (Admin only) lists **festivals, receipts and collections** separately.
  - An item whose festival is deleted **cannot be restored** until the festival is.
  - Restoring a festival restores only the items deleted *with* it.
- **Permanent delete** removes the document **and every subcollection under it** (logs, bills, funds, notes, to-dos, memories). Firestore never does this automatically.
- **Automatic purge:** items deleted over **30 days** ago are permanently deleted by the **Admin's app**, at most once a day. Today's date is recorded in `app_config/maintenance.lastPurgeAt`.
- Batches and transactions hold at most **450 writes** (`AppLimits.maxWritesPerCommit`). Split bigger jobs with `commitInChunks` (`firestore_writer.dart`), putting the step that finishes the job (the festival doc) last and making the job safe to run again. Run them through `runSafeSave(..., timeout: AppLimits.bulkJobTimeout)`.
- Permanent deletes and the purge use `FinanceService.purgeBill` / `purgeFund` / `purgeFestival` only; never write a second recursive delete.
- Totals and lists must never count an item whose festival is deleted.

## 6. Time
- Every stored time comes from the server: `createdAt`, `updatedAt`, `deletedAt`, `lockedAt`, `lastActivityAt`, log times. Use `FieldValue.serverTimestamp()`. *(from T04)*
- Build writes with the helpers in `lib/core/services/firestore_writer.dart` (`commitWrites` / `runWriteTransaction`, `commitInChunks` for jobs over 450 writes, `queueLog`, `queueFestivalActivity`). These run a **transaction**; never use a plain `set`/`update`/`add`/`delete` or a `WriteBatch` for an app save (they queue offline). Every change inside a festival also writes `lastActivityAt` in the same transaction.
- When reading, models must handle a pending server timestamp (null for a moment after writing). Use the estimated value, or fall back to now.
- User-chosen dates (receipt date, collection date) are normal dates the person picks. These can't be in the future.

## 7. Roles and permissions
- Get the current user's role, username and uid **only** from the shared current-user provider (`lib/core/providers/current_user_provider.dart`). *(from T03)*
  - Don't open new role streams on screens.
  - Don't look up the current user's own username again.
- **Until the role has loaded, show the most restrictive UI.** No + buttons, no menus. This prevents the "+ button flashes for a second" bug.
- Permission logic lives in `PermissionService` (and the provider). Screens ask it; they don't repeat the rules. Hub items use `PermissionService.canManageHubItem`.
- **Every permission in the UI must also be enforced in `firestore.rules`** *(from T12)*. When you add a feature that writes data, update the rules in the same task.
- Current matrix:
  - **Admin:** everything.
  - **Member:** add receipts and collections; edit or delete their own within **5 minutes**; settle their own reimbursement; add hub items, and edit or delete their own within **1 hour**; tick to-dos.
  - **Viewer:** read only.
  - Festivals (create, rename, pin, delete, clone, lock): **Admin only**.

## 8. Limits and constants *(from T03)*
- All numbers live in `lib/core/constants/app_limits.dart`. Nothing is hard-coded on screens. That includes:
  - image limits: 2 MB, sizes, qualities
  - edit window: 5 min
  - hub creator window: 1 h
  - max memories per festival: 2
  - text lengths: names 30, titles and others as they are now
  - amount digits: 7
  - trash retention: 30 days
  - auto-lock inactivity: 30 days
  - unlock reason: 100 characters
  - save timeout: 15 s
  - online-check timeout: 5 s
  - first year in the year picker: 2025

## 9. Money
- Amounts are **whole rupees stored as `int`**. No decimals, no doubles in storage.
- A refund is a **collection with a negative amount**.
- Calculations:
  - Cash Spent = receipts paid from the fund
  - To Be Paid = receipts with `isReimbursement == true`
  - Cash Balance = total collections − cash spent
- All of these are computed in one shared function *(from T03: `computeBudget`)*.
- Display with the shared Indian formatter (`formatAmountInIndian` / the shared currency format).

## 10. Reuse before you write
Check `lib/core` first. Shared pieces:
- `receipt_image_picker` (`pickPhoto`, `ReceiptImagePicker`)
- `budget_summary_card` + `computeBudget` (`lib/features/finance/utils/budget.dart`)
- `vendor_tile` (+ `showAddVendorDialog` in `lib/features/hub/widgets/add_vendor_dialog.dart`)
- `date_picker_field`
- `safe_save` (`runSafeSave`, `runSafeTransaction`, `runSafeUpload`, `isServerReachable`, `SafeSaveException`, `FestivalLockedException`)
- `online_only` (`OnlineOnly`, `isOfflineOf`), `offline_banner`, `app_network_image`, `connectivity_provider`
- `async_action_button`
- `current_user_provider`
- `app_limits`
- `empty_states`
- `loading_messages`
- `file_saver`
- `shared_stream` (`SharedStream`: one listener shared by several widgets, replays the latest value)

If something is needed in two places, move it into `lib/core` instead of copying it. Fix bugs in the shared piece, not in copies.

## 11. Files and structure
- One screen per file. One section or widget per file when a screen has unrelated parts (tabs, dialogs).
- **Split a file once it passes about 500 lines** or holds unrelated sections.
- Services (`*_service.dart`) talk to Firebase; screens don't call `FirebaseFirestore.instance` directly.
- Keep features in `lib/features/<area>/{models,screens,services,widgets}`.

## 12. Firestore usage and free-tier budget
- **No whole-collection or unfiltered reads on screens.** Filter on the server (`where`), never download everything and filter on the phone.
- Every new query that needs a composite index gets that index added to **`firestore.indexes.json`** (repo root, wired in `firebase.json`; the full index list lives there, since T08) in the same task. Indexes are free; never avoid one by reading more data.
- Create streams **once** (in `initState`, a `late final` field, or cached per input like the selected year), **never inside `build()`**. The same goes for one-shot reads in a `FutureBuilder`. When several widgets show the same stream, wrap it in `SharedStream` (`core/utils/shared_stream.dart`) and `dispose()` it when its input changes and in `dispose()`.
- Cancel every manual `.listen()` in `dispose()`.
- Avoid repeated lookups: cache usernames, and use the provider for the current user.
- Rough budget per action: opening the dashboard should cost reads in proportion to **this year's** data, not all years.

## 13. Security rules *(from T12)*
- `firestore.rules` is the real enforcement. App checks are only for the user interface.
- Any new collection, field that gets written, or permission needs a rules update and a rules test (`tools/rules-tests/rules.test.js`) in the same task. Run `npm test` in `tools/rules-tests` (Firestore emulator; needs Java 17+); every test must pass.
- Reads: any signed-in user. Writes: by role, as in section 7. Anything without a rule is denied, so a new collection or subcollection is unusable until it gets one.
- The rules mirror the app's writes exactly: created docs carry `createdBy == uid` and `createdAt` = server time; logs carry `changedBy == uid` and `timestamp` = server time; every write inside a festival needs the festival open (not locked, not in Trash). Keep these when changing a save.
- Each `get()` in a rule costs a read and a request may make at most 20 distinct ones: keep rules that run on bulk jobs (Trash, purge) free of per-item reads of *other* documents.
- To try the app against the rules, use the emulator click-through in `tools/rules-tests/README.md` (`--dart-define=USE_EMULATOR=true`, debug builds only).
- Never publish rules outside the release task unless the task says so. Firebase keeps old versions in its history for rollback.

## 14. Secrets and privacy (the repo is public)
- **Never commit:**
  - service-account keys
  - `key.properties`
  - keystores (`*.jks`)
  - backup files
  - `.env` files
  - any personal data: emails, phone numbers, user IDs, real names in examples
- Backups are kept **outside git**: the git-ignored `backups/` folder on the laptop, copied to a private Google Drive folder. The service-account key lives outside the repo folder (`tools/backup` refuses one inside it).
- The Firebase web config and Cloudinary cloud name / unsigned preset are public by design. Security comes from the rules.

## 15. UI text
- Use Material icons, not emoji, wherever an icon exists. Emoji show as empty boxes in the web build.
- Messages are short and plain, and say what to do next.
- Keep the existing teal Material 3 theme and dark-mode support.

## 16. Git and releases
- **One branch per task:** `task/txx-<slug>`. Merge into `main` with `git merge --no-ff`, then push `main`.
- Commit messages: `Txx: <summary>`. Release commits: `Release vX.Y: <summary>`.
- **Releases use annotated tags** (`git tag -a v3.9 -m "..."`) and are pushed explicitly (`git push origin v3.9`). `pubspec.yaml`'s version must match the tag.
- Before risky database work (Trash, rules, releases), the user runs the backup script (`tools/backup`).
- When a release changes data formats or rules, raise `min_required_version` in `app_config/settings`, so older APKs are forced to update.
