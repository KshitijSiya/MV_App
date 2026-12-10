# MV Sync — project guide for Claude sessions

Read this first in every session. It is short on purpose; details live in `docs/`.

## What the app is
MV Sync is a private app for a housing society's youth committee to manage **festival money**.
The committee takes cash from society management for each festival (Ganesh Chaturthi, Holi, Kojagiri Pournima…), spends it, collects receipts, and returns what is left.

The app has two core goals:
1. **Replace the paper process.** Every expense is a receipt (photo + title + amount), every amount received or returned is a collection, and everyone can see the balance.
2. **Keep records across years.** Past festivals stay available to plan budgets and negotiate with vendors.

Everything else (notes, to-dos, vendors, memories, member directory) is a helper feature.

**Roles:**
- **Admin:** exactly one owner; ownership moves only by offer and accept.
- **Member:** can add; can edit or delete their own entries for 5 minutes.
- **Viewer:** read-only. New sign-ups start as Viewer.

The app ships as an Android APK (shared over WhatsApp) and a website (`mvmm-app.web.app`), which iPhone users use. The GitHub repo is **public**.

## Stack
- **App:** Flutter (Dart), Material 3 with a teal seed colour. State uses `provider`.
- **Database:** Firebase Firestore on the **free Spark plan**: no Cloud Functions, no paid backups. Budget is 50k reads and 20k writes per day.
- **Sign-in:** Firebase Auth with email + password. The email-verification screen is only checked inside the app.
- **Photos:** Cloudinary, unsigned uploads (cloud `dfvst2rac`, preset `mv_app_preset`). Folders are `receipts/` and `memories/`. The app cannot delete photos.
- **Website hosting:** Firebase Hosting serves `build/web` (see `firebase.json`).
- **App updates:** `app_config/settings` in Firestore holds `latest_version`, `min_required_version` and `update_url`, which `UpdateChecker` reads.

## Folder map
- `lib/main.dart`: app start, themes, the web layout frame (max width 600).
- `lib/core/`: shared code (CONVENTIONS §10):
  - `constants/app_limits.dart` (every limit), `providers/current_user_provider.dart` (uid, username, role)
  - `services/`: `safe_save.dart` (`runSafeSave`, `runSafeUpload`), update check
  - `widgets/`: `receipt_image_picker`, `date_picker_field`, `budget_summary_card`, `vendor_tile`, `async_action_button`, update checker
  - `utils/`: file saving, empty states, loading messages, `SharedStream` (one listener shared by several widgets)
- `lib/features/auth/`: login, sign-up, email verification, `AuthService`, `UserService` (roles, admin transfer).
- `lib/features/shell/`: `MainShell` (shows the admin-transfer offer and hosts the dashboard).
- `lib/features/finance/`: `screens/dashboard/` (dashboard, festival list and card, festival dialogs, clone, export), `screens/festival/` (festival screen: Finance + Hub tabs, expenses, collections, add-collection dialog, admin menu + lock banner, schedule skeleton), add/edit/details/log screens for receipts, `FinanceService`, export (PDF/CSV), Cloudinary `StorageService`, `PermissionService`, `utils/budget.dart` (`computeBudget`).
- `lib/features/hub/`: `screens/hub/` (Hub tab switcher + one file per section: to-dos, notes, vendors, memories), global vendor directory, member directory (+ `widgets/member_contact_dialog.dart`), `HubService`, `widgets/add_vendor_dialog.dart` (shared by both vendor lists).
- `lib/features/admin/`: Admin Management (Users tab, Trash tab).
- `lib/features/more/`: profile and settings, theme provider.
- `tools/`: scripts that run on a laptop (backup, restore, backfills, rules tests). Added from T01.
  - `tools/backup/` (see its README): set `$env:MV_SA_KEY` to the key path, then `npm install`, `npm run backup`, `npm run restore -- <folder>` (dry run; `--collection <path> [--recursive]`, `--confirm` to write).
  - `tools/rules-tests/` (see its README): `npm install`, `npm test` runs the `firestore.rules` tests on the emulator (Java 17+). `node tools/rules-tests/audit.js` (read-only, `MV_SA_KEY`) checks live data against the rules. Emulator click-through: `--dart-define=USE_EMULATOR=true` (debug only).
  - `tools/backfill/` (see its README): one-off data fixes, e.g. `node tools/backfill/name_lower.js` (dry run; `--confirm` to write). Uses `tools/backup`'s packages and `MV_SA_KEY`.
- `docs/`: everything below.

## Read before working
1. `docs/CONVENTIONS.md`: rules every change must follow.
2. `docs/DECISIONS.md`: what the owner decided, and why. **Do not "fix" a decision.** If one seems wrong, ask the user.
3. `docs/ARCHITECTURE.md`: the database layout and main flows.
4. `docs/ROADMAP.md`: task order and status.
5. `docs/FUTURE.md`: parked ideas. Don't build them unless asked.
6. `docs/TESTING.md`: the pre-release test checklist (emulator with seeded test data, then live). Update it when a task adds something testable.

## How to run a task (the user says "Do task Txx")
1. Read `docs/tasks/Txx-*.md` fully, then check in `docs/ROADMAP.md` that its prerequisite tasks are ✅. If not, stop and tell the user.
2. `git checkout main && git pull`, then `git checkout -b task/txx-<slug>` (branch name is in the roadmap).
3. Re-check the line references in the task file against the current code, since earlier tasks move code around. Then implement exactly what the task file says. If something seems to need a new decision, ask the user; don't guess.
4. Run `flutter analyze` and make sure there are no new issues (every task). Builds are slow, so run them only when needed:
   - If the task adds or changes a package or touches `pubspec.yaml`, `android/`, `web/`, `main.dart` or other platform-specific code: build the affected platform(s) (`flutter build web`, `flutter build apk --debug`) and open the web build to check it starts without console errors.
   - Otherwise skip the builds (`flutter analyze` catches compile errors).
   - T13 (release) and any Android toolchain fix always build both.
5. Do the task file's **Verification** checks. Tell the user which ones need them (for example logging in as Member, or using a phone).
6. Update `docs/ROADMAP.md` (status ✅, date, and any user actions done), plus any docs the task changed (`ARCHITECTURE`, `CONVENTIONS`, `DECISIONS`).
7. Commit with the message `Txx: <short summary>`, then `git checkout main && git merge --no-ff task/txx-<slug>` and `git push origin main`. Ask before pushing if the user hasn't already said to.
8. End with a clear list of **anything the user must do** in the Firebase console, Cloudinary, or on the laptop.

**Never** deploy hosting, publish Firestore rules, or build a release APK outside T13, unless a task file says so explicitly.

## Hard rules (details in CONVENTIONS)
- Every save goes through the shared safe-save helper: **online-only**, never queued offline, always stops the spinner, shows a plain message.
- Every money change writes its log **in the same batch or transaction**.
- Stored times use **server timestamps**, never the phone clock.
- Deletes are soft (`isDeleted`), then Trash, then the 30-day purge. A permanent delete also removes subcollections.
- Get the role and username only from the shared current-user provider (after T03). Hide write buttons until the role has loaded.
- Photos are compressed, limited to **2 MB at pick time**, and shown through the cached image widget.
- Limits live in `lib/core/constants/app_limits.dart`. Reuse the shared widgets; don't copy code.
- No whole-collection reads; filter on the server. New composite queries go in `firestore.indexes.json`.
- Streams are created once, never inside `build()`.
- The repo is public: **no keys, backups or personal data** (emails, phone numbers, UIDs) in commits or docs.
- Use Material icons, not emoji, in the UI (emoji show as boxes on web).
