# T06 — Quick fixes

**Branch:** `task/t06-quick-fixes` · **Depends on:** T05

## Goal
A group of small, agreed fixes:
- a date picker for collections
- validation in the collection dialog
- cloning copies name + icon only
- drop the hidden start/end dates
- the new festival order
- check the single 2 MB limit
- web page metadata
- remove emoji that render as boxes

## Background
- **Collection dialog** (`festival_hub_screen.dart` `_showAddFundDialog` ~75-195):
  - `dateReceived: DateTime.now()` is always used, so late entries get the wrong date (a Ganesh collection was dated weeks after the festival)
  - empty amount or name makes **Add** silently do nothing
  - loading never resets on error (safe-save from T03/T05 fixes that part)
- **Clone** (`dashboard_screen.dart` `_showCloneYearDialog` ~303-445, the loop ~420-438):
  - calls `addFestival(name, year, type, startDate: now, endDate: now + 7 days, createdBy)`
  - **doesn't copy `iconName`**, so clones get the default icon
- **`startDate`/`endDate`** are written by `addFestival` (create ~164-170 and clone ~426-433) and used only to sort the dashboard list (`dashboard_screen.dart` ~927-931). Nothing shows them.
- **Order:** `FinanceService.getFestivalsStream` sorts by `createdAt` ascending, then the dashboard re-sorts pinned first and `startDate` descending.
- **Web metadata:**
  - `web/index.html`: `<meta name="description" content="A new Flutter project.">` (line ~21), `apple-mobile-web-app-title` "mv_app" (~26), `<title>mv_app</title>` (~44)
  - `web/manifest.json`: name/short_name "mv_app", description "A new Flutter project."

  These show in WhatsApp link previews, iPhone "Add to Home Screen", and the browser tab while loading.
- **Emoji** in UI text render as empty boxes on web (the vendor 📞 was fixed in T03). Others exist, for example 👑 in the admin transfer texts (`main_shell.dart`, `admin_panel_screen.dart`) and 🎉 in snackbars.

## Decisions that apply
D9 (date picker, default today, no future) · D16 (pinned → oldest first) · D17 (drop dates) · D18 (clone name + icon only) · D14 (2 MB) · CONVENTIONS §15.

## Steps
1. **Collection/refund dialog:**
   - add the shared `DatePickerField` (default today, no future dates, first date `AppLimits.firstYear`) for both contribution and refund; save it as `dateReceived`
   - show inline validation: "Enter an amount", "Enter who it was received from / refunded to"
   - saving goes through safe-save (T05); the dialog closes only on success
2. **Clone:** create each clone with `name`, `iconName`, `type`, `year` = selected year, `createdBy`, server `createdAt`, `isPinned: false`, `isDeleted: false`. Copy nothing else. Keep the "skip if the same name already exists this year" rule. Use safe-save; show a summary ("Cloned 3 festivals, skipped 1 that already exists").
3. **Drop start/end dates:**
   - `FestivalModel`: make `startDate`/`endDate` optional (nullable), stop writing them in `toMap`, read old values without failing
   - remove the parameters from `addFestival` and both callers
   - dashboard sort: **pinned first, then `createdAt` ascending (oldest → newest)**
3a. **Create festival dialog** (`dashboard_screen.dart` ~150-175): adjust to the new `addFestival` signature; nothing else changes.
4. **2 MB check:** grep for `5 * 1024 * 1024` and any other size checks. Only `AppLimits.maxImageBytes` may remain.
5. **Web metadata:**
   - `index.html`: description "MV Sync — festival funds, receipts and records for our society committee."; `apple-mobile-web-app-title` "MV Sync"; `<title>MV Sync</title>`
   - `manifest.json`: `name` "MV Sync", `short_name` "MV Sync", the same description, `background_color`/`theme_color` matching the app's teal (`#006A71`) and dark background
6. **Emoji audit:** `grep -rnP "[\x{1F300}-\x{1FAFF}\x{2600}-\x{27BF}]" lib`. Replace emoji in visible UI text with Material icons placed next to the text (for example `Icons.workspace_premium` for the crown), or remove them where purely decorative. Leave PDF/CSV export text alone unless it renders badly.

## Verification
- Add a collection dated last week, and a refund dated yesterday: the lists and export show those dates. Future dates can't be picked. Empty fields show messages.
- Clone last year's festivals into a test year: icons match the originals, nothing inside is copied, and duplicates are skipped with a message.
- The dashboard list shows the pinned festival on top, then oldest-created → newest. Older festivals with the old date fields still load.
- The browser tab says "MV Sync" from the first moment. A WhatsApp preview of the site link shows the new description (WhatsApp may cache old previews; test with `?v=2`).
- No emoji boxes anywhere in the web build (check the admin transfer dialog, snackbars and vendors).
- `flutter analyze` clean; builds pass.

## Done when
All six fixes are in, behaviour matches the decisions, and ARCHITECTURE notes (start/end dates no longer written) are confirmed.
