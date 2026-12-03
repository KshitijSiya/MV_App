# T05 — Online-only saves & offline viewing

**Branch:** `task/t05-offline` · **Depends on:** T04

## Goal
- **Saves either reach the server or clearly fail.** Nothing is queued on the phone to upload later. This prevents duplicates when several people are working.
- **Viewing works offline:** saved data, plus photos already viewed.
- The app tells people when they're offline.
- The README's offline claim is corrected.

## Background
- Firestore **queues** normal writes when offline and uploads them later. The `await` never finishes, so the spinner spins forever.
  - Adding a timeout alone is dangerous: the queued write still uploads later. The person sees "failed", adds it again, and creates a duplicate.
  - **Transactions are never queued**; they fail when offline. That's the core of this task.
- Firestore's device cache is on by default on Android (offline viewing of data already works in the APK) but **off on web**.
- Photos load with `Image.network` (no disk cache), so they don't show offline:
  - `bill_details_screen.dart` ~407 and ~490
  - `edit_bill_screen.dart` ~318
  - `hub_tab.dart` ~1062
- `README.md` line ~20 claims full offline support with automatic syncing.

## Decisions that apply
D12 (view offline, edit online; no queue) · D13 (automatic photo cache 30 days / 200 files; no download button) · D11 (no duplicate warning) · CONVENTIONS §2, §3.

## Steps
1. **Online check** in `safe_save.dart`: `Future<bool> isServerReachable()`.
   - Reads `app_config/settings` with `GetOptions(source: Source.server)` under `AppLimits.onlineCheckTimeout`. That doc is tiny and readable by everyone.
   - Returns false on any error or timeout.
   - `runSafeSave` calls it first. If false → "No internet. Connect and try again." and stop.
2. **Transactions instead of batches/plain writes.** `runSafeSave` gets a variant taking `Future<void> Function(Transaction tx)`. It runs `FirebaseFirestore.instance.runTransaction(...)` with `AppLimits.saveTimeout`.
   - Convert every app write path to use it: the T04 batch builders become transaction writers, plus hub writes, festival admin actions, role changes and transfer.
   - Writes that need a read first (for example the T07 memory slot check) read inside the transaction.
   - Sign-up and login stay as they are (Auth, not Firestore).
3. **Receipt photo order:**
   - check online → upload to Cloudinary (with its own timeout and a clear "Photo upload failed" message) → transaction
   - if the transaction fails after the upload, show the error; the orphan photo is accepted (D15)
4. **Offline banner and disabled buttons:**
   - Add `connectivity_plus`.
   - Create `lib/core/providers/connectivity_provider.dart`, combining:
     - the connectivity stream (instant "no network" detection)
     - Firestore snapshot metadata `isFromCache` on a cheap always-open listener (the current user's doc from the CurrentUser provider), to detect "network but no server"
   - Show a slim banner (`lib/core/widgets/offline_banner.dart`) at the top of the main screens: *"Offline — showing saved data. Adding and editing need internet."*
   - While offline, all add/edit/delete/settle/lock buttons are disabled (greyed, with a tooltip). Viewing, export of data already on the device, and navigation still work.
5. **Photo cache:** add `cached_network_image`.
   - Create one shared widget, `lib/core/widgets/app_network_image.dart`, using a `CacheManager` with `stalePeriod: 30 days` and `maxNrOfCacheObjects: 200` (values in `AppLimits`).
   - Replace all 4 `Image.network` uses. Keep `StorageService.getOptimizedImageUrl` for sizing.
   - The export PDF image download (`export_service.dart` `_downloadImageBytes`) can stay as it is.
6. **Web offline viewing:** turn on Firestore persistence for web at startup in `main.dart` (with `cloud_firestore` 4.x: `FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true)` before first use). If multi-tab problems show up, handle them gracefully (fall back to no persistence, no crash). Confirm the APK keeps its default.
7. **README:** replace the offline bullet with: "**Works offline for viewing:** recently loaded data and viewed receipt photos stay available without internet. Adding or editing needs a connection, so nothing is ever saved twice."
8. Update ARCHITECTURE §3 Offline and CONVENTIONS if any names differ.

## Verification
On the APK, and on the web with DevTools "Offline":
- Turn on airplane mode → the banner appears within a few seconds and write buttons are disabled.
- With the network off (simulate by toggling it after opening a dialog): saving a receipt or collection fails within about 5 s with "No internet". **Turn the network back on and wait 2 minutes: no new document appears** (nothing was queued).
- Slow network (DevTools "Slow 3G"): the save either succeeds or fails with a message within about 15 s. The spinner never hangs.
- Open 3 receipt photos online, go offline, kill and reopen the app: the data shows and the 3 photos show. An unopened photo shows a placeholder, not a crash.
- Web: load the dashboard, go offline, refresh: the data still shows.
- Normal online saves still work for Admin and Member; the logs from T04 are still written.

## Done when
No write path can queue offline, the offline UI works, viewed photos are cached, the web caches data, and the README is honest.
