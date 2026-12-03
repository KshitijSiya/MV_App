# T11 — Split large files

**Branch:** `task/t11-split-files` · **Depends on:** T10 · **Pure refactor, no behaviour change.**

## Goal
Break the biggest screens into one file per section, so future changes (by people or AI) touch less code and are less risky.

## Background
Line counts before T02–T10 (they'll have changed; re-measure with `wc -l`):
- `lib/features/finance/screens/dashboard_screen.dart`: ~1,333 lines. Year picker, budget card (moved to core in T03), festival list + card menu, add/rename/delete festival dialogs, clone dialog, export dialog + action sheet, Android banner, FABs.
- `lib/features/hub/screens/hub_tab.dart`: ~1,293. To-Do, Notes, Vendors and Memories sections plus their dialogs.
- `lib/features/finance/screens/festival_hub_screen.dart`: ~821. Tabs, add-collection dialog, delete dialog, rename/delete festival, expenses list, collections list, schedule skeleton (keep, D34), lock UI from T10.
- `lib/features/admin/screens/admin_panel_screen.dart`: ~698+. Users tab, Trash tab (rewritten in T09).
- Also check `member_directory_screen.dart` (~546), `export_service.dart` (~604), `profile_screen.dart` (~457).

## Decisions that apply
D35 · CONVENTIONS §11 (split past ~500 lines or unrelated sections; one section per file).

## Steps
1. Re-measure the files. Split any file over ~500 lines that holds unrelated sections. Suggested target layout:
   - `features/finance/screens/dashboard/`:
     - `dashboard_screen.dart` (scaffold, year state)
     - `festival_list.dart`
     - `festival_card.dart`
     - `festival_dialogs.dart` (add/rename/delete)
     - `clone_festivals_dialog.dart`
     - `export_dialog.dart`
   - `features/hub/screens/hub/`:
     - `hub_tab.dart` (switcher)
     - `todo_section.dart`
     - `notes_section.dart`
     - `vendors_section.dart`
     - `memories_section.dart`
   - `features/finance/screens/festival/`:
     - `festival_hub_screen.dart`
     - `expenses_tab.dart`
     - `collections_tab.dart`
     - `add_collection_dialog.dart`
     - `festival_admin_menu.dart`
     - keep `schedule` as its own small file
   - `features/admin/screens/admin/`:
     - `admin_panel_screen.dart`
     - `users_tab.dart`
     - `trash_tab.dart`
2. Move code **as is**: only imports, private→public renames where needed, and constructor parameters for state that was shared. Keep stream creation once, in the owning state. No logic changes, no "while I'm here" improvements.
3. Update imports across the app. Delete nothing that's still used.
4. Update `CLAUDE.md` folder map and ARCHITECTURE §2 (screen table) with the new paths.

## Verification
- `flutter analyze` clean; web + APK builds.
- A full click-through as Admin, Member and Viewer gives **identical** behaviour:
  - dashboard: year switch, pin, clone, export, add/rename/delete festival (test year)
  - festival: both tabs, add/delete receipt and collection (test), lock/unlock banner
  - hub: all 4 sections
  - admin: users + trash
- `git diff --stat` shows mostly moved lines. Spot-check that no logic changed.

## Done when
No screen file is over ~500 lines with unrelated sections, behaviour is identical, and docs point to the new paths.
