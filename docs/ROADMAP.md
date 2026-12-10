# Roadmap — v3.9 "Fixes & hardening"

Do the tasks **in order**: each one depends on the ones above it. One task per Claude Code session: say **"Do task Txx"**.
Each session ticks its row, fills in the date, and adds any console or laptop actions to the log below.

| Task | Title | Depends on | Branch | Status | Done on |
|---|---|---|---|---|---|
| T00 | Planning docs (this folder, CLAUDE.md) | — | `task/t00-docs` | ✅ | 2026-12-03 |
| T01 | [Backup & restore scripts](tasks/T01-backup-scripts.md) | T00 | `task/t01-backup` | ✅ | 2026-12-03 |
| T02 | [Remove unused code](tasks/T02-remove-unused-code.md) | T01 | `task/t02-cleanup` | ✅ | 2026-12-04 |
| T03 | [Shared building blocks](tasks/T03-shared-building-blocks.md) | T02 | `task/t03-building-blocks` | ✅ | 2026-12-04 |
| T04 | [Server time & atomic logs](tasks/T04-server-time-and-logs.md) | T03 | `task/t04-time-logs` | ✅ | 2026-12-04 |
| T05 | [Online-only saves & offline viewing](tasks/T05-online-only-and-offline-view.md) | T04 | `task/t05-offline` | ✅ | 2026-12-04 |
| T06 | [Quick fixes](tasks/T06-quick-fixes.md) | T05 | `task/t06-quick-fixes` | ✅ | 2026-12-04 |
| T07 | [To-do per-item updates & memories limit](tasks/T07-todos-and-memories.md) | T06 | `task/t07-todos-memories` | ✅ | 2026-12-04 |
| T08 | [Read-cost fixes & index file](tasks/T08-read-costs-and-indexes.md) | T07 | `task/t08-read-costs` | ✅ | 2026-12-04 |
| T09 | [Trash overhaul](tasks/T09-trash-overhaul.md) | T08 | `task/t09-trash` | ✅ | 2026-12-04 |
| T10 | [Festival locking](tasks/T10-festival-locking.md) | T09 | `task/t10-locking` | ✅ | 2026-12-04 |
| T11 | [Split large files](tasks/T11-split-large-files.md) | T10 | `task/t11-split-files` | ✅ | 2026-12-04 |
| T12 | [Firestore security rules](tasks/T12-security-rules.md) | T11 | `task/t12-rules` | ✅ | 2026-12-10 |
| T13 | [Release v3.9](tasks/T13-release-v3.9.md) | T12 | `task/t13-release` | ☐ | |

**Release:** everything ships together in T13 as **v3.9** (website + APK, forced update, annotated tag `v3.9`). Nothing is deployed before T13.

## Where every review item went
Use this to check nothing was forgotten.

| Review item | Task |
|---|---|
| Collection/refund date picker (default today) | T06 |
| Error handling everywhere (spinner always stops, plain messages, timeout) | T03 (helper), T05 (online-only), T06 (collection dialog) |
| Saves never queued offline (no duplicates); offline banner; "view offline, edit online" claim | T05 |
| Receipt save on weak signal | T05 |
| One 2 MB photo limit, checked at pick | T03, confirmed in T06 |
| Viewed photos cached (30 days / 200 files) | T05 |
| To-do per-item updates (no lost ticks); no undo | T07 |
| Memories limit race (transaction) | T07 |
| Clone copies name + icon only; drop start/end dates; order pinned → oldest first | T06 |
| Trash: festivals/receipts/collections, restore rules, cascade delete, 30-day auto purge | T09 |
| Atomic logs; collection 'created' log; View log for collections | T04 |
| Delete unused v2 code; remove username sync on launch | T02 |
| Shared blocks: constants, safe-save, current-user provider, photo picker, budget card, vendor tile, date picker | T03 |
| 26 role listeners → one provider; username lookups per to-do tick | T03, T07 |
| Years list kept 2025 → current + 1 | No change (D20) |
| Pinned auto-open on logout | No change: already works (D19) |
| Split large files | T11 |
| Web page metadata ("A new Flutter project", "mv_app") | T06 |
| Emoji boxes on web (📞 etc.) | T03 (vendor tile), T06 (audit) |
| Server timestamps instead of phone clock | T04 |
| Permanent delete leaves logs / subcollections behind | T09 |
| Cloudinary photo deletion | FUTURE (laptop script) |
| Festival locking (Admin, deliberate unlock, 30-day inactivity auto-lock, unsettled badge) | T10 (+ `lastActivityAt` in T04) |
| Growing read costs (dashboard reads all years, rebuilt streams, same-name scan, sign-up scans all users, Trash N+1, listener leak) | T08 (Trash query in T09) |
| Composite indexes as code | T08 |
| Backups | T01 |
| Firestore security rules | T12 (published in T13) |
| Forced update for v3.9 | T13 |
| Play Store preparation | FUTURE |

## User actions log
Each session adds a line here when the owner does something outside the code (Firebase console, Cloudinary, laptop).

| Date | Task | Action |
|---|---|---|
| 2026-12 | (review) | Deleted the 4 old v2 composite indexes; kept `bills` collection-group (isDeleted, year). |
| 2026-12-04 | T01 | Generated the service-account key (kept outside the repo, path in user env var `MV_SA_KEY`). First backup taken (270 documents), dry-run restore checked, folder copied to private Google Drive. |
| 2026-12-04 | T02 | `usernames` count (17) equals `users` count (17), checked in the 2026-12-04 backup, so the start-up username sync was removed. |
| 2026-12-04 | T08 | Deployed `firestore.indexes.json` (`bills` + `funds` collection-group, both Enabled; nothing deleted). Ran `tools/backfill/name_lower.js --confirm` (4 festivals updated; re-run shows nothing to do). App checks passed in debug. |
| 2026-12-04 | T09 | Backup taken before running the new build (`backups/2026-12-04_1706`, copied to Drive). Deployed `firestore.indexes.json` (Trash + purge indexes, `isDeleted` collection-group overrides; nothing deleted). Trash verification checks passed on a test festival. |
| 2026-12-04 | T10 | **Pending (do at T13, before the release goes out):** take a backup, then `node tools/backfill/last_activity.js` (dry run, then `--confirm`). Festivals idle for more than 30 days (e.g. Ganesh 2026) will show as locked after release; that's expected. |
| 2026-12-10 | T12 | Ran `tools/rules-tests/audit.js` on the live data (read-only): nothing blocking, no backfill needed. Notes: 3 festivals without `lastActivityAt` (the T10 backfill at T13 covers them), 4 old array to-do groups (convert on first tick), 18 leftover logs of receipts deleted before T09 (harmless). Rules written and tested; **not published** (T13 publishes them). |
