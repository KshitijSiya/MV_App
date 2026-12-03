# T08 — Read-cost fixes & index file

**Branch:** `task/t08-read-costs` · **Depends on:** T07

## Goal
Keep Firestore reads **in proportion to this year's data**, not every year ever, so the free daily limit (50,000 reads) is never hit as years pile up. Also keep indexes in code.

## Background
**How reads are counted:** every document returned = 1 read. A listener's first load counts every document; after that, only changed documents.

Problems found:
1. **Dashboard totals** (`FinanceService.getAllBillsStream` / `getAllFestivalFundsStream`, `finance_service.dart` ~306-332) use `collectionGroup('bills'|'funds')` **with no filter**, download every receipt and collection from every year, then filter on the phone. The comment says filters were "removed to avoid requiring a composite index". In year 5 that could be about 750+ reads per dashboard open. 20 people × 5 opens a day during a festival would pass the daily limit.
2. Those streams are created **inside `build()`** (`dashboard_screen.dart` `_buildGlobalBudgetCard` ~702), so redraws re-subscribe.
3. **Same-name festivals** (`getSameNamedFestivalsStream`, ~522) reads **every festival ever** and compares lower-cased names on the phone. It's used in `festival_hub_screen.dart:64` with a manual `.listen()` that is **never cancelled**, so it leaks after leaving the screen.
4. **Sign-up** (`AuthService.signUpWithEmailAndPassword` ~132-139) reads the **whole `users` collection** to check a username, even though the `usernames` registry exists. Two people signing up with the same name at the same moment can both pass.
5. Trash reads one query per festival (`getAllDeletedFestivalBillsStream` ~772). **This is fixed in T09**; don't touch it here.
6. Role listeners and username lookups per to-do tick were fixed in T03/T07.

**Indexes:** the console has `bills` collection-group (isDeleted ↑, year ↑). The 4 old v2 indexes were deleted. There's no `firestore.indexes.json` yet, and `firebase.json` has no `indexes` entry.

## Decisions that apply
CONVENTIONS §12 · D4 (usernames unique, renamable later).

## Steps
1. **Dashboard queries:**
   - `collectionGroup('bills').where('year', isEqualTo: y).where('isDeleted', isEqualTo: false)`, and the same for `funds`
   - keep the `festivals/` path filter on the result
   - return `FestivalBillModel` / `FestivalFundModel`
2. **Create streams once per selected year:** in state, recreate only when the year changes (`initState` + year-change handler). The same applies to `getFestivalsStream(year)` used by the list and the FAB (`dashboard_screen.dart` ~897 and ~1115). Use one stream instance per year for both.
3. Grep for **any other stream or `.get()` created inside `build()`** across `lib/` (`StreamBuilder(stream: _x.get...(`). Move each into state.
4. **Same-name festivals:**
   - add a `nameLower` field, written on create, rename (`updateFestival`) and clone
   - query `festivals.where('nameLower', isEqualTo: lower).where('isDeleted', isEqualTo: false)`
   - in `festival_hub_screen.dart`, store the subscription and cancel it in `dispose()` (or use a `StreamBuilder` with a stream created once)
5. **Backfill script** `tools/backfill/name_lower.js` (reuses `tools/backup/common.js` and `MV_SA_KEY`): sets `nameLower` on every festival missing it. Dry run by default, `--confirm` to write. Document it in `tools/backup/README.md`, or give it its own README.
6. **Sign-up username claim** (`auth_service.dart`):
   - remove the full `users` read
   - after creating the Auth user, run a **transaction**: read `usernames/{lower}`. If it exists, throw `username-already-in-use` (then delete the new Auth user as now). Otherwise create `usernames/{lower}` and `users/{uid}` in the same transaction.
   - keep `isUsernameAvailable` for the live check on the form
7. **`firestore.indexes.json`** (new, at the repo root), containing:
   - `bills` collection-group: `isDeleted` ASC, `year` ASC (already exists; listing it keeps it)
   - `funds` collection-group: `isDeleted` ASC, `year` ASC
   - `festivals` collection: `nameLower` ASC, `isDeleted` ASC (only if Firestore asks for it; equality-only queries often don't need one. Run the query in debug and add exactly what the error link asks for)
   - (T09 adds the Trash purge indexes)

   And `firebase.json` → `"firestore": { "rules": "firestore.rules", "indexes": "firestore.indexes.json" }`.
8. Note in CONVENTIONS §12 the final index list location (already planned).

## User actions
1. `firebase deploy --only firestore:indexes`. If the CLI asks to **delete indexes not in the file, answer No**. Wait until the indexes show "Enabled" in the console.
2. Run the backfill: `node tools/backfill/name_lower.js` (dry run), then with `--confirm`.
3. Add a line to the ROADMAP User actions log.

## Verification
- In debug, no Firestore "requires an index" errors on the dashboard or the festival screen.
- Firestore console → Usage: open the dashboard once and switch the year twice. Reads are about this year's receipts + collections + festivals, not all years.
- Leave a festival screen and come back several times: no growing number of listeners (DevTools / logs).
- The year switcher inside a festival (same name in other years) still lists the right festivals, including ones with different capitalisation after the backfill.
- Sign up two test accounts with the same username at almost the same time: one fails with "username already in use". The `usernames` count still equals the `users` count.
- Totals on the dashboard are unchanged.
- `flutter analyze` clean; builds pass.

## Done when
Dashboard reads scale with one year, no streams are created in `build()`, there are no listener leaks, sign-up doesn't scan users, and indexes live in `firestore.indexes.json` and are deployed.
