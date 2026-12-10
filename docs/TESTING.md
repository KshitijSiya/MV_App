# Pre-release test checklist (v3.9, before T13)

This checks everything from T01–T12 before the release. Each check names the task it comes from; the full
"Verification" list is at the end of each `docs/tasks/Txx-*.md`. Tick a box when the result matches. When
something doesn't, write what happened next to it, and fix it in a small branch before T13.

There are two parts:
- **Part A — Emulator** (most checks). The app runs on your laptop against local, fake data **with the new
  security rules**. Nothing touches the live database. Pre-aged data lets you test the 5-minute, 1-hour and
  30-day rules without waiting.
- **Part B — Live, on your phone** (a short smoke test). Things the emulator can't show: the APK, airplane
  mode, photo upload and caching, the web offline cache, the laptop backup. The new rules are **not** live
  until T13, so Part B doesn't test permissions; repeat its short list once more right after T13 publishes
  the rules.

---

## Part A — Emulator

### A0. Setup (three PowerShell windows, from the repo folder)

Needs Java 17+, Node, the Firebase CLI and Flutter (all already installed), and `npm install` once in
`tools/backup` and `tools/rules-tests`.

1. **Emulators** (keep open; the UI at http://localhost:4000 shows every document):
   ```powershell
   firebase emulators:start --only firestore,auth --project mvmm-app
   ```
2. **Seed** (wipes the emulators and loads the test data; run it again any time to start over):
   ```powershell
   $env:FIRESTORE_EMULATOR_HOST="127.0.0.1:8080"; $env:FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:9099"; node tools/rules-tests/emulator_seed.js
   ```
3. **App** (debug build pointed at the emulators; first start takes a few minutes):
   ```powershell
   flutter run -d web-server --web-port 5056 --dart-define=USE_EMULATOR=true
   ```
   Open http://localhost:5056 in Chrome. For a **second user at the same time**, open the same address in an
   **Incognito window** (or a second Chrome profile): each window keeps its own sign-in.

Keep Chrome DevTools open (F12 → Console) and note any red errors.

**Accounts** (emulator only, password `test1234`): `admin@test.local` (TestAdmin, Admin),
`member@test.local` (TestMember, Member), `member2@test.local` (TestMember2, Member),
`viewer@test.local` (TestViewer, Viewer).

> **Important:** the Admin's **first** sign-in after seeding runs the daily Trash purge (A6). If you want to
> see the "before" state, look at the Emulator UI (Firestore tab) first, or sign in as Member/Viewer first.

### Seeded test data

This year (dashboard default):

| Festival | State | What it's for |
|---|---|---|
| **Ganesh Test** (pinned) | Open, active | Budget numbers, receipts/collections, logs, Member windows, notes, to-dos (incl. an old v3.8 list), memories, Trash items |
| **Holi Test (locked)** | Locked by Admin, ₹500 unsettled | Lock banner, hidden controls, unlock, "₹500 unsettled" badge |
| **Navratri Test (idle 40 days)** | Auto-locked, settled | 30-day auto-lock, no badge when settled |
| **Diwali Test (no lastActivityAt)** | Auto-locked from creation date, ₹600 unsettled | Old festival before the T10 backfill |
| **Kojagiri Test (unlocked yesterday)** | Open again | Unlock restarts the 30-day clock; Festival Log shows the reason |
| **Trash Walkthrough Test** | Open, R1–R3 + C1–C2 | The T09 delete/restore/forever steps |
| Deleted Festival Test | In Trash 10 days | Restoring a festival with its items; "Restore … first" |
| Expired Festival Test | In Trash 31 days | Removed by the Admin's first sign-in (purge) |

Last year: **GANESH test** (same name, different capitals, for the year switcher), **Holi Test**, **Old Dates
Test** (has the old start/end date fields). Global: two vendors, one member contact (linked to TestMember).

**Expected numbers** (before you change anything):
- Ganesh Test: collections **₹11,500** · cash spent **₹4,450** · to be paid **₹1,500** · balance **₹7,050**
- This year's dashboard card: collections **₹17,500** · cash spent **₹8,150** · to be paid **₹1,500** · balance **₹9,350**
- Last year's dashboard card: collections **₹8,000** · cash spent **₹5,000** · to be paid **₹0** · balance **₹3,000**

Write the exact labels of the four numbers as the app shows them; only the values matter.

### A1. Sign-up, sign-in and roles (T03, T08, T12)
- [ ] Sign up a new account (any `@test.local` email, new username) → lands on the verify-email screen. *(The
      emulator doesn't send emails; seed accounts are pre-verified. Check in the Emulator UI → Firestore that
      `users/<new>` has role **Viewer** and a `usernames/<name>` doc exists.)*
- [ ] Sign up with the username `testmember` (any capitals) → refused: "username already in use". No extra
      `users` doc appears.
- [ ] As **Viewer**: no + buttons, no menus, no edit/delete anywhere, and they **never flash** while loading
      (reload the dashboard and a festival a few times).
- [ ] As **Viewer**: can open every festival, both tabs, receipt details, View log, export.
- [ ] As **Admin** → Admin Management → Users: change TestViewer to Member. In TestViewer's window the +
      buttons appear **without reloading**. Change back to Viewer: they disappear.
- [ ] Admin Management is not reachable for Member/Viewer.

### A2. Dashboard (T06, T08)
- [ ] Order: **Ganesh Test** (pinned) on top, then oldest → newest: Holi, Navratri, Kojagiri, Diwali, Trash
      Walkthrough.
- [ ] Lock icon on Holi, Navratri and Diwali for every role. **Admin only** also sees "₹500 unsettled" (Holi)
      and "₹600 unsettled" (Diwali); Navratri shows no amount.
- [ ] Yearly card shows the expected numbers (above). Deleted/expired festivals don't count.
- [ ] Switch to last year: 3 festivals, all with the lock icon (idle for a year); Admin sees "₹3,000 unsettled"
      on GANESH test only. Card shows the last-year numbers. Old Dates Test opens fine.
- [ ] Pin another festival (Admin): it moves to the top and Ganesh Test is unpinned. Pin works on a locked one too.
- [ ] Ganesh Test opens automatically once per page load (pinned auto-open, D19); not again when you go back.
- [ ] Console: no "requires an index" or permission errors while switching years and opening festivals.
- [ ] Browser tab title says **MV Sync**.

### A3. Festivals: add, rename, clone, delete (T06, T08, T10)
- [ ] Admin: add a festival in **next year** (name + icon). It appears; Member/Viewer have no add button.
- [ ] Admin: rename it and change the icon. Rename also works on **Holi Test (locked)**.
- [ ] Admin: from next year, clone from last year → GANESH test, Holi Test, Old Dates Test appear with the
      **same icons** and **nothing inside**. Clone again → the duplicates are skipped with a message.
- [ ] Inside **Ganesh Test**, the year switcher lists **GANESH test** (last year) too.
- [ ] Admin: delete a festival you added (it goes to Trash, see A6). Delete is **not offered** on Holi Test (locked).

### A4. Receipts (T03, T04, T05, T10, T12)
Use **Ganesh Test**.
- [ ] Member: Add Receipt with a photo → saved; the budget card updates. View log shows "created" by TestMember.
      *(Photos upload to the real Cloudinary `receipts/` folder even on the emulator; use a small test photo.)*
- [ ] Pick a photo **over 2 MB** (e.g. a large PNG screenshot) → refused **immediately** with "Photo is too
      large (over 2 MB)…", before filling anything else.
- [ ] Member: within 5 minutes, edit that receipt (change the amount) → saved; log shows "edited".
- [ ] Member: after **5 minutes** (wait, or use the seeded **Flowers** receipt, which is already 6 minutes old)
      → no edit/delete buttons.
- [ ] TestMember2: on TestMember's new receipt → no edit/delete buttons.
- [ ] Admin: edit **Flowers** and **Pre-v3.9 receipt (no createdAt)** → both save.
- [ ] **Sweets (To Be Paid)**: TestMember (its creator) sees Settle → settle → "To Be Paid" drops by ₹1,500,
      cash spent rises by ₹1,500; log shows "reimbursement settled". TestMember2 sees no Settle.
- [ ] Member: delete own receipt within 5 minutes → it disappears and goes to Trash; log shows "deleted".
- [ ] Empty title or amount → a message, not a silent button. Amount over 7 digits isn't accepted.

### A5. Collections and refunds (T04, T06)
- [ ] Member: add a collection dated **last week** → the list shows that date. Future dates can't be picked;
      the picker starts at today.
- [ ] Add a **refund** dated yesterday → shows as negative and lowers collections.
- [ ] Every collection's ⋮ → **View log** (any role, including Viewer) shows "created" with the username.
- [ ] Member: delete own collection within 5 minutes → gone, log "deleted". The seeded **₹2,500 Wing B**
      collection (6 minutes old) has no delete for TestMember.
- [ ] Viewer: no delete on any collection.
- [ ] Export (festival PDF and CSV, and the yearly export): the dates and amounts match the screen.

### A6. Trash (T09)
**First Admin sign-in after seeding** (purge runs once a day):
- [ ] **Expired Festival Test** is gone everywhere (Emulator UI: the festival and its receipt, logs and note are
      deleted). **Expired receipt (deleted 31 days ago)** in Ganesh Test is gone too.
- [ ] `app_config/maintenance.lastPurgeAt` is now today. Signing in as Member/Viewer never changes it.
- [ ] Trash → **Festivals**: Deleted Festival Test, "2 receipts · 1 collection", deletes in about 20 days.
- [ ] Trash → **Receipts**: Old banner (≈25 days), Legacy delete (**30 days**: it had no delete date, so it
      got one now), Duplicate (≈18 days). Duplicate's Restore says **"Restore Deleted Festival Test first"**.
- [ ] Trash → **Collections**: Wrong entry ₹400 (≈28 days).
- [ ] Restore **Deleted Festival Test** → it's back on the dashboard with Tent, Food and its ₹2,000
      collection (each with a "restored" log). **Duplicate** stays in Trash and can now be restored.

**Trash Walkthrough Test** (the T09 steps):
- [ ] Delete R1 on its own → Trash → Receipts shows R1 ("Deletes in 30 days").
- [ ] Delete the festival → Trash → Festivals shows it ("2 receipts · 2 collections"); R2, R3, C1, C2 are
      **not** listed separately; R1 is, and its Restore says "Restore Trash Walkthrough Test first".
- [ ] Restore the festival → R2, R3, C1, C2 come back with "restored" logs; R1 stays in Trash and can now be restored.
- [ ] Delete it again → **Delete forever** → in the Emulator UI the festival and **every** doc under it
      (bills, funds, all logs, the note) are gone, R1 included.
- [ ] Dashboard totals never include items of a deleted festival.
- [ ] Member/Viewer: no Trash tab.

### A7. Locking (T10)
- [ ] **Holi Test (locked)**, every role: the "Locked — this festival's records are final." banner. No Add
      Receipt / Add Fund, no edit/delete/settle, no note/to-do/memory changes. View log and export still work.
      Admin also sees "₹500 unsettled" and an Unlock button.
- [ ] **Navratri Test** and **Diwali Test**: same, from inactivity.
- [ ] Admin: Unlock Holi → must type the **exact** festival name **and** a reason. Festival Log (settings menu)
      shows "locked" and "unlocked" with the reason. Writes work again.
- [ ] **Kojagiri Test**: open (unlocked yesterday); its Festival Log shows the unlock reason.
- [ ] Admin: Lock **Ganesh Test** → warning "₹… still unsettled. Lock anyway?" → lock. Everyone sees the lock
      icon on the dashboard. Then unlock it again.
- [ ] **Two windows**: open Ganesh Test as Member in one, lock it as Admin in the other. The Member's screen
      shows the banner at once. A dialog the Member had already open fails with "This festival is locked" and
      nothing is saved.
- [ ] Vendors stay editable while a festival is locked (they're global).

### A8. To-dos (T07)
Use **Ganesh Test** → Hub → To-dos.
- [ ] Member and Admin tick items; the name of who ticked shows. Viewer can't tick.
- [ ] **Two windows** (TestMember and TestMember2): tick **different** items of "Pandal setup" within a second
      → **both** stay ticked. Repeat: one ticks while the other (creator, see below) adds an item.
- [ ] Whole-group tick ticks every item.
- [ ] **Old checklist (v3.8 array format)**: shows its 3 items with the existing tick and name. Tick one → in the
      Emulator UI `items` is now a map (`l0`, `l1`, `l2`) with every item, tick and name kept.
- [ ] "Pandal setup" is 2 hours old: TestMember (creator) has **no** menu. Create a new group as TestMember →
      Add Items / Rename / Delete work (within 1 hour). TestMember2 has no menu on it. Admin has the menu on all.
- [ ] DevTools → Network: ticking causes no `users` reads.

### A9. Notes, memories, vendors, member directory (T03, T07)
- [ ] Notes: **Budget plan** (2 h old) has no edit for TestMember; a new note by TestMember can be edited and
      deleted; TestMember2 can't touch it; Admin can edit/delete any note.
- [ ] Memories: add one photo (1 / 2). **Two windows**: both add a photo at the same moment → exactly **one**
      succeeds, the other says "Memory limit reached (2 photos)". The counter is right. With 2/2 the add button
      is gone. The creator can delete within 1 hour; the Admin always.
- [ ] Vendors (Hub and the global directory): phone icon (not a box). **Decor Vendor Test** (2 h old) can't be
      deleted by TestMember; a new vendor by TestMember can; TestMember2 can't; Admin can.
- [ ] Member directory: only the Admin can add/edit/delete; **Secretary Test** shows its link to TestMember.

### A10. Online-only saves on the web (T05)
Chrome DevTools → Network → throttling.
- [ ] **Offline**: the banner appears within a few seconds and every add/edit/delete button is greyed out
      ("Needs internet").
- [ ] Open the Add Collection dialog, then switch to **Offline**, then Save → "No internet. Connect and try
      again." within about 5 s; the spinner stops. Back **online** and wait 2 minutes → **no** new collection
      appears.
- [ ] **Slow 3G**: a save either succeeds or shows a message within about 15 s; the spinner never hangs.

### A11. Admin transfer (T03, T12)
- [ ] Admin → Users → transfer to TestMember. TestMember's window shows the offer. **Decline** → it's gone.
- [ ] Offer again, Admin **cancels** → TestMember's dialog disappears.
- [ ] Offer again, TestMember **accepts** → TestMember is Admin, TestAdmin is Member (TestAdmin's Admin screen
      closes with "You are now a Member"). Only one Admin in the Users list. Transfer back the same way.
- [ ] Viewer/TestMember2 never see an offer meant for TestMember.

### A12. Look and feel (T06)
- [ ] No emoji boxes anywhere on the web (admin transfer dialog, snackbars, vendors).
- [ ] Dark mode (profile) works on every screen and is remembered after reload.
- [ ] Profile → About shows the version.

---

## Part B — Live, on your phone and the website

Uses the **live** database, so only touch a throwaway festival. Write the dashboard's four numbers for this
year **before** starting, and check they're the same at the end.

**Setup:** as Admin, add a festival **"Release Test"** in **next year** (so it never shows in this year's
totals). Install a debug APK on your phone (`flutter build apk --debug`, or `flutter run` with the phone
connected). Delete the festival forever at the end (B6). Its test photos stay in Cloudinary (the app can't
delete photos, D15).

### B1. Laptop backup (T01)
- [ ] `npm run backup` in `tools/backup`: the summary counts match the Firebase console (festivals, users).
- [ ] `npm run restore -- <that folder>` (dry run) lists documents and writes nothing.
- [ ] `git status` shows no backup or key files.

### B2. Phone basics (T03, T04, T05)
- [ ] Add a receipt with a camera photo and one from the gallery; both upload and show.
- [ ] Set the phone clock **2 hours wrong**, add a receipt → in the Firebase console its `createdAt` and the log
      `timestamp` are the **real** time. Set the clock back.
- [ ] Open 3 receipt photos, turn on **airplane mode**, kill and reopen the app → the banner shows, the data
      and those 3 photos show, an unopened photo shows a placeholder (no crash), and write buttons are greyed.
- [ ] Airplane mode on **while** a collection dialog is open → Save → "No internet". Airplane mode off, wait
      2 minutes → nothing new appears.

### B3. Website (T05, T06)
- [ ] Load the dashboard, DevTools → Offline, refresh → the data still shows (web offline cache).
- [ ] The tab says "MV Sync" from the first moment; on an iPhone (Safari) the icons show (no boxes).
- [ ] Optional: share `https://mvmm-app.web.app/?v=2` on WhatsApp → the new description shows.

### B4. Two devices at once (T07, T10)
- [ ] Phone (Member) + laptop (another account): tick different to-do items of one group within a second →
      both stay ticked.
- [ ] Lock "Release Test" on the laptop while the phone has it open → the phone shows the banner; a save fails
      with "This festival is locked".

### B5. Real data still right (T02, T08, T09)
- [ ] This year's dashboard numbers are the same as before you started.
- [ ] Each real festival opens; its year switcher lists the same festival in other years.
- [ ] Trash (Admin) shows the real deleted items with sensible "Deletes in N days".

### B6. Clean up
- [ ] Delete "Release Test" → Trash → **Delete forever**. Dashboard numbers unchanged.

---

## After T13 (rules published, v3.9 released)
Quick repeat on the live app, now with the new rules:
- [ ] Each role signs in; the dashboard and a festival open with no errors.
- [ ] Member adds and deletes (within 5 minutes) a receipt and a collection on a test festival; Viewer can't.
- [ ] A to-do tick, a note and a memory work for a Member.
- [ ] Admin: Trash opens, lock/unlock works, Admin Management works.
- [ ] An old APK (v3.8) is forced to update.
