# Firestore rules tests and data audit (T12)

`firestore.rules` (repo root) is the real permission check (CONVENTIONS §13). This folder holds:

- `rules.test.js`: the rules test matrix, run against the **local Firestore emulator** (never the live database)
- `audit.js`: a read-only check of the **live** data for documents the rules would treat differently from the app
- `emulator_seed.js`: test accounts and sample data for clicking through the app on the emulator

Needs Java (JDK 17+), Node 18+ and the Firebase CLI (`firebase --version`).

## Run the rules tests

```powershell
cd tools/rules-tests
npm install    # once
npm test       # starts the Firestore emulator, runs every test, stops it
```

`npm test` reads `../../firestore.rules` fresh each run. All tests must pass before a rules change is committed.
If an emulator is already running (`firebase emulators:start --only firestore`), use `npm run test:only` instead.

Test users are made-up ids: `admin` (Admin), `mem` and `mem2` (Members), `viewer` (Viewer), and signed-out.
Each test starts from fresh seed data (see `seed()` in `rules.test.js`): open, manually locked, auto-locked,
unlocked and deleted festivals, with receipts, collections, notes, to-dos, memories and vendors.
The writes copy what the app's services send, so "allowed here" means the real save is allowed.

What it covers: Viewer/Member/Admin/signed-out × every collection and action, including the Member 5-minute
window (4 min yes, 6 min no), creator 1-hour hub window, settling, Trash restore and purge (with a 450-write
transaction), the full admin-transfer batch (and every partial one), username create/delete, `app_config`,
locked festivals (nothing inside writable until unlock), collection-group queries, memory slots, and
to-do ticking (including v3.8's array format being refused and old array groups converting on first tick).

### Known limits
- **To-do ticks:** rules can't loop over a map, so for a Member who isn't the group's manager the rules check
  that only `items` changes and no item is added or removed, but not which fields inside an existing item
  change. The app changes only `isDone` and `completedByName`.
- **Logs:** a Member/Admin may add a log entry (as themself, with server time) under any receipt or collection
  of an open festival; the rules don't check that the parent changed in the same request. Entries can never
  be edited, and always show who wrote them.

## Audit the live data

Read-only. Uses the service-account key, like `tools/backup` (run `npm install` there first).

```powershell
$env:MV_SA_KEY="C:\...\mv-sa.json"
node tools/rules-tests/audit.js
```

It prints **BLOCKING** items (a normal app action on that doc would be refused) and **NOTES** (allowed, worth
knowing). It prints ids only. Exit code 2 when anything is blocking.

## Click-through on the emulator

Runs the real app (debug build) against local emulators with these rules, so nothing touches the live data.
Use three PowerShell windows, from the repo folder:

1. Emulators (Firestore + Auth, using `firestore.rules`; UI at http://localhost:4000):
   ```powershell
   firebase emulators:start --only firestore,auth --project mvmm-app
   ```
2. Test accounts and sample data (once the emulators are up; data is lost when they stop):
   ```powershell
   $env:FIRESTORE_EMULATOR_HOST="127.0.0.1:8080"; $env:FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:9099"; node tools/rules-tests/emulator_seed.js
   ```
   Accounts (emulator only): `admin@test.local`, `member@test.local`, `member2@test.local`, `viewer@test.local`,
   password `test1234`. Festivals: "Demo Ganesh" (open) and "Demo Holi (locked)", in the current year.
3. The app, pointed at the emulators (debug builds only; `USE_EMULATOR` is ignored in release builds):
   ```powershell
   flutter run -d chrome --dart-define=USE_EMULATOR=true
   ```

Then sign in as each role and use every screen. Expected: no permission errors in normal use; blocked
actions (which the UI normally hides) show "You don't have permission to do this".
