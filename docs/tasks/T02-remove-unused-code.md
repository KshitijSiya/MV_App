# T02 — Remove unused code

**Branch:** `task/t02-cleanup` · **Depends on:** T01

## Goal
Delete the leftover v2 code (about 2,200 lines of files plus about 350 lines in `FinanceService`) that no screen can reach, and the username sync that runs on every app start. Behaviour must not change.

## Background
- v2 used yearly "bill categories", shopping lists and one shared fund pool. v3 moved everything under `festivals/{id}`. The old data in Firestore is **already deleted** by the owner; the old code is still here.
- This was checked by following imports from `lib/main.dart`: `FinanceHomeScreen` is never opened, and the screens below are only opened from it or from each other.
- `AuthService.syncExistingUsernamesToRegistry()` (`auth_service.dart:73`) is called from `MainShell.initState` (`main_shell.dart:23`). On **every app open** it reads every user and rewrites every `usernames` doc. It was a one-time fix for duplicate usernames and has done its job.

## Decisions that apply
D33 (delete unused code; git keeps it) · **D34: KEEP** festival `type == 'advanced'` and `_buildScheduleTab` in `festival_hub_screen.dart` (future planner skeleton) · KEEP `core/utils/file_saver*.dart` (used through conditional exports) · KEEP `PermissionService.canDeleteFund` (used by the Collections list) · KEEP `BillLogModel` (used by festival logs).

## Steps
1. Delete these files, after confirming each is still unreferenced (`grep` the class name):
   - `lib/features/finance/screens/finance_home_screen.dart`
   - `lib/features/finance/screens/bills_list_screen.dart`
   - `lib/features/finance/screens/fund_management_screen.dart`
   - `lib/features/finance/screens/bill_categories_screen.dart`
   - `lib/features/finance/screens/shopping_list_categories_screen.dart`
   - `lib/features/finance/screens/shopping_list_items_screen.dart`
   - `lib/features/finance/widgets/bill_card.dart`
   - `lib/features/events/screens/events_screen.dart` (and the empty `events` folder)
   - `lib/features/finance/services/migration_service.dart`
   - `lib/core/utils/toast_utils.dart`
   - models: `fund_model.dart`, `shopping_list_item_model.dart`, `bill_category_model.dart`
2. `FinanceService` (`lib/features/finance/services/finance_service.dart`): remove the legacy methods.
   - `addBill`, `getBillsStream`, `deleteBill`, `updateBill`
   - `addFund`, `deleteFund`, `getFundsStream`
   - `addBillCategory`, `getBillCategoriesStream`, `updateBillCategory`, `deleteBillCategory`
   - the shopping-list methods
   - `_createBillLog` and `getBillLogsStream` (top-level `bill_logs`)
   - **Keep** the festival-era methods.
3. Dashboard: `getAllBillsStream` returns the old `BillModel`. Change it to return `FestivalBillModel` and update `dashboard_screen.dart` (`_buildGlobalBudgetCard`, about line 702). Then delete `bill_model.dart` if nothing else uses it.
4. `StorageService` (`storage_service.dart`):
   - remove `pickImage()` (unused; `pickMemoryImage` stays until T03)
   - remove the no-op `deleteReceiptImage` if it has no callers; if it has callers, remove the calls too
5. Remove `syncExistingUsernamesToRegistry()` and its call in `main_shell.dart:23`. Leave `initState` clean.
6. `permission_service.dart:6`: replace the "5 minutes for testing (change to 60 before APK release)" comment with "5-minute edit window (owner decision D5)". Keep the value at 5.
7. `test/widget_test.dart`: keep a trivial test that compiles (for example `expect(1, 1)`), or delete it if `flutter test` isn't used. It mustn't import deleted files.
8. `flutter pub get`, `flutter analyze`. Fix only problems caused by the removals.
9. `pubspec.yaml`: remove dependencies that are now unused, if any (check `uuid`, `http`, `image`, `firebase_storage`). Only remove one if no file imports it **and** the web and APK builds still pass.

## User actions
- Before merging: Firebase console → Firestore → check the **`usernames` document count equals the `users` count** (the registry is complete, so the sync can go). If they differ, tell the session; it will add a one-off fix through the T01 tooling instead.

## Verification
- `flutter analyze`: no new issues. `flutter build web` and `flutter build apk --debug` both succeed.
- Run the app as Admin and click through:
  - dashboard
  - each festival's Finance and Hub tabs
  - add/edit/details of a receipt (on a test festival)
  - add/delete a collection (test festival)
  - export PDF/CSV
  - Admin Management (Users + Trash)
  - profile, member directory, vendors
- Dashboard totals are **identical** to before. Write down the yearly card's four numbers before starting, and compare.

## Done when
All listed code is gone, the app behaves exactly as before, the builds pass, and ROADMAP/ARCHITECTURE are updated (remove "removed in T02" notes).
