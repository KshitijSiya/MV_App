# T03 — Shared building blocks

**Branch:** `task/t03-building-blocks` · **Depends on:** T02

## Goal
Create the shared pieces every later task builds on, and switch the existing screens over to them. **Behaviour stays the same**, except two intended fixes: the 2 MB limit is checked when picking, and vendors show a phone icon instead of the 📞 emoji box.

## Background: duplication found in the review
- **Role checks:** `AuthService.getUserRoleStream()` is used in **26 places**, often created inside `build()`, so each redraw opens a new Firestore listener.
  - Current-user username lookups are repeated too: `AuthService.getCurrentUserName()` (one read every time, including every to-do tick), and `UserService.getUsernameByUid(currentUid)`.
  - The "hide + until the role is known" fix (dashboard FAB, `dashboard_screen.dart` ~1107) must be kept.
- **Photo picking:** copied in `add_bill_screen.dart:51-109` and `edit_bill_screen.dart:96-154` (5 MB check), plus `StorageService.pickMemoryImage` (`storage_service.dart:53`).
  - The upload limit in `StorageService.uploadReceiptImage/uploadMemoryImage` is **2 MB**, so a 3 MB photo passes the picker and fails only at save.
- **Date picker:** copied in add/edit receipt (`_presentDatePicker`).
- **Budget card:** `_buildGlobalBudgetCard` + `_buildSummaryColumn` (`dashboard_screen.dart` ~702-790) and `_buildBudgetHealthCard` + `_buildSummaryColumn` (`festival_hub_screen.dart` ~334-395), with the same maths copied at ~546-562.
- **Vendor list item:** `global_vendors_screen.dart:~103` and `hub_tab.dart:~790`, both with `Text('📞 ${vendor.phone}')`, which shows as a box on web.
- **Error handling:** most saves have no try/catch. The collection dialog (`festival_hub_screen.dart:75-195`) can spin forever.

## Decisions that apply
CONVENTIONS §1, §2, §7, §8, §9, §10 · D14 (2 MB) · D5/D6 (windows).

## Steps
1. **`lib/core/constants/app_limits.dart`**: one `AppLimits` class with static consts:
   - `maxImageBytes = 2 * 1024 * 1024`
   - receipt image: 1280 px, q80
   - memory image: 1920 px, q88
   - `editWindowMinutes = 5`
   - `hubCreatorWindow = Duration(hours: 1)`
   - `maxMemories = 2`
   - `maxNameLength = 30` (and other existing text limits found in the code)
   - `maxAmountDigits = 7`
   - `trashRetentionDays = 30`
   - `autoLockInactivityDays = 30`
   - `saveTimeout = 15 s`
   - `onlineCheckTimeout = 5 s`
   - `firstYear = 2025`

   Replace the hard-coded copies (`PermissionService.editWindowMinutes`, `HubService.maxMemories`, the 1-hour checks in `hub_tab.dart` and `global_vendors_screen.dart`, `AmountInputFormatter`'s 7, the dashboard's 2025).
2. **`lib/core/providers/current_user_provider.dart`** (`ChangeNotifier`, using the existing `provider` package):
   - Listens to `FirebaseAuth.authStateChanges`. When signed in, it opens **one** listener on `users/{uid}`.
   - Exposes `uid`, `username`, `email`, `role`, `isLoaded`, `isAdmin`, `isMember`, `isViewer`, `canWrite` (Member or Admin).
   - Clears on sign-out.
   - Register it in `main.dart` (MultiProvider with `ThemeProvider`).
   - Replace **every** `getUserRoleStream()` use with `context.watch<CurrentUserProvider>()` (or `select`).
   - Where a screen showed nothing while waiting, show nothing while `!isLoaded`. Keep the "most restrictive until loaded" rule (CONVENTIONS §7).
   - Replace current-user `getCurrentUserName()` and `getUsernameByUid(currentUid)` calls with `provider.username`. **Other people's** usernames still go through `UserService.getUsernameByUid` (cached).
   - Afterwards, remove `AuthService.getUserRoleStream` and `getCurrentUserName` if they're unused.
3. **`lib/core/services/safe_save.dart`**: `Future<bool> runSafeSave(BuildContext context, Future<void> Function() action, {String? successMessage})`.
   - Runs the action with `AppLimits.saveTimeout`.
   - Maps errors to friendly text:
     - `TimeoutException` / `unavailable` → "No internet…"
     - `permission-denied` → "You don't have permission…"
     - a custom `FestivalLockedException` → "This festival is locked" (the class is defined here, thrown later in T10)
     - anything else → "Something went wrong, please try again"
   - Shows a SnackBar and returns true or false. Never throws to the caller.
   - Leave a clearly marked spot for T05's online check + transaction. Don't add it yet.
   - Use it for the existing saves:
     - add/edit receipt
     - delete receipt
     - settle reimbursement
     - add/delete collection (dialog: loading flag reset in `finally`, close only on success)
     - festival add/rename/delete/pin/clone
     - hub add/edit/delete
     - memory upload
     - role change
     - transfer
4. **`lib/core/widgets/receipt_image_picker.dart`**: one widget (or a helper function plus a preview widget).
   - A camera/gallery bottom sheet; compression settings as parameters (receipt or memory preset from `AppLimits`).
   - **2 MB check right after picking**, with the message from CONVENTIONS §1.
   - Preview from bytes (web-safe), "remove photo" action, and an existing-URL preview for edit.
   - Use it in `add_bill_screen`, `edit_bill_screen` and memories (`hub_tab.dart` `_pickAndUploadMemory` ~1134). Delete `StorageService.pickMemoryImage` and the copied `_pickImage`/`_showImageSourceDialog`.
   - Keep the 2 MB guard in `StorageService` upload as a final safety net, using `AppLimits`.
5. **`lib/core/widgets/date_picker_field.dart`**: a tappable field showing the formatted date. Parameters `initialDate`, `firstDate` (default `DateTime(AppLimits.firstYear)`), `lastDate` (default today: **no future dates**), `onChanged`. Use it in add/edit receipt (T06 uses it for collections).
6. **`lib/features/finance/utils/budget.dart`**:
   - `BudgetSummary computeBudget(List<FestivalBillModel> bills, List<FestivalFundModel> funds)` → totalFunds, cashSpent (non-reimbursement), pendingDues (reimbursement), cashBalance = totalFunds − cashSpent. Use **int** rupees.
   - **`lib/core/widgets/budget_summary_card.dart`** with a title parameter ("Yearly Budget 2026" or none). Use both in the dashboard and the festival screen. Delete the duplicated `_build...` methods.
7. **`lib/core/widgets/vendor_tile.dart`**: name, `Icons.phone` + number, notes, call/WhatsApp buttons, an optional trailing menu (edit/delete according to permissions passed in). Use it in `global_vendors_screen.dart` and `hub_tab.dart`.
8. Update `CLAUDE.md` folder map and CONVENTIONS §10 if any names differ from the ones planned here.

## Verification
- `flutter analyze` clean; web + APK debug builds.
- As **Admin**, **Member** and **Viewer** (test accounts):
  - the same buttons and menus appear as before
  - + buttons never flash for a Viewer
  - the role change in Admin Management is reflected live (the provider updates)
- Pick a photo over 2 MB (for example a PNG screenshot): it's rejected **immediately** with the message. A normal photo works for receipts and memories.
- Budget numbers on the dashboard and festival screen are identical to before.
- Vendors show a phone icon on web (no box).
- Turn the network off and save a collection: the spinner stops within the timeout and a "No internet" message appears. Before T05, Firestore may still queue the write; that's expected and fixed in T05.
- Rough count: number of Firestore listeners opened when the dashboard opens (DevTools/console) is clearly lower than before.

## Done when
All shared pieces exist and are used, no duplicate copies remain, behaviour is unchanged apart from the two intended fixes, and docs are updated.
