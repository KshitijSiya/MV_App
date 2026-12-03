# T07 — To-do per-item updates & memories limit

**Branch:** `task/t07-todos-memories` · **Depends on:** T06

## Goal
- Two people ticking different to-do items at the same moment must **both** be saved.
- Two people adding a memory photo at the same moment must not go past the limit of 2.

## Background
- To-do groups live at `festivals/{id}/todos/{groupId}`, with `items` as an **array**.
  - `TodoGroupModel.fromFirestore` (`todo_group_model.dart` ~78-96) gives each item the **array index** as its id.
  - Every tick, add, or remove (`hub_tab.dart` `_toggleTodoItem` ~289, `_toggleEntireGroup` ~314, `_removeTodoItem` ~337, add items ~455-470) rebuilds the **whole list** from the phone's copy and overwrites it with `HubService.updateTodoGroupItems` (`hub_service.dart` ~146).
  - So two near-simultaneous changes: the second wipes out the first. Index-based ids also shift when an item is removed.
- Each tick also called `getCurrentUserName()` (one read). From T03 the CurrentUser provider supplies the username.
- **Memories:** `HubService.maxMemories` (now `AppLimits.maxMemories = 2`). The check (`canAddMemory`, `hub_service.dart` ~203) counts documents and then adds with an auto id, so two simultaneous adds can make 3. Memories use auto ids; the UI shows "N / 2 Photos".
- Permissions: ticking is allowed for non-Viewers (`canCheck`). Managing a group (add item, rename, delete) is Admin, or the creator within 1 hour (`canManage`).

## Decisions that apply
D30 (tap to tick, **no undo**, no confirmation; per-item updates) · D31 (max 2 memories, transaction) · CONVENTIONS §2 (safe-save), §6.

## Steps
1. **New to-do item format:** `items` becomes a **map** keyed by a stable item id (a short random id, for example from `uuid` or a Firestore auto id). Each value is `{text, isDone, createdBy, creatorName, completedByName, createdAt, order}`; `order` is a number used for display order.
   - `TodoGroupModel.fromFirestore` reads **both** formats: an old array (use the index for order and a generated id for display) or the new map. Items sort by `order`.
   - Writing a group creates the map format.
   - Item `createdAt` becomes `FieldValue.serverTimestamp()` (allowed inside a map, not inside an array). T04 left array items on the phone clock for that reason.
2. **Per-item updates** via `update()` with field paths (inside safe-save transactions from T05), touching **only** that item:
   - Tick/untick: `items.<id>.isDone`, `items.<id>.completedByName`, plus `festivals/{id}.lastActivityAt`.
   - Tick or untick the whole group: one update setting every item's `isDone`/`completedByName` (acceptable as a group action).
   - Add items: set `items.<newId>` = new item with `order` = max + 1.
   - Remove item: `items.<id>` = `FieldValue.delete()`.
   - Rename group: `title` only.
3. **Converting old groups:** the first write to an old-format group runs in a transaction: read the doc; if `items` is a list, convert it to the map (keeping order and every field), then apply the change. Existing groups (currently one, with 3 items) keep all their data.
4. **No undo**: ticking stays as it is now.
5. **Memories:** switch to fixed document ids **`slot1`** and **`slot2`**.
   - Adding = a transaction that reads both slot docs and writes into the first empty one. If both exist → "Memory limit reached (2 photos)."
   - Check the limit **before** uploading the photo too (cheap read), so a full festival doesn't upload anything.
   - Deleting a memory deletes its slot doc, which frees the slot.
   - Existing memories with auto ids (currently none) are still read. Count all docs for the limit, and when a slot is needed, the transaction treats any non-slot docs as occupying slots.
   - Update `getMemoriesStream` ordering (by `createdAt`).
6. Use the CurrentUser provider's username for `completedByName`/`creatorName` (no reads per tick).
7. Update ARCHITECTURE (`todos.items` map, memories `slot1/slot2`).

## Verification
- Two devices (or web + APK) as two Members: tick different items of the same group within a second. **Both stay ticked.** Repeat with tick + add item, and tick + remove item.
- The existing old-format group still shows correctly, converts on the first change, and keeps all items, ticks and names.
- Add a memory on two devices at the same moment when 1 slot is free: exactly one succeeds, the other shows the limit message. "N / 2" is always right.
- Viewer can't tick; Admin and creator-within-1h can manage.
- Network monitor: ticking causes no `users` reads.
- `flutter analyze` clean; builds pass.

## Done when
To-do changes never overwrite each other, old data converts safely, the memories limit holds under simultaneous adds, and docs are updated.
