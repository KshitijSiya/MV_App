# Decisions log

The owner made these decisions after a full review (Nov–Dec 2026). Each one lists **what was decided** and **why**.
A future session must not reverse one without asking the owner. When a decision changes, edit it here and add the date.

## Access and accounts
| # | Decision | Why |
|---|---|---|
| D1 | New sign-ups become **Viewer immediately** and can read everything. **Email verification is not required** by the database rules (the app still shows the verify-email screen). | Simple for a small society group. The risk (anyone who finds the website can read the data) is accepted for now. An approval step ("Pending" role) belongs to the multi-society v4 idea (see FUTURE). |
| D2 | Firestore rules lock **writes** by role; **reads** are allowed for any signed-in user. | Writes are the real danger: someone making themselves Admin, changing the APK link, or editing money. Reads stay open because of D1. |
| D3 | **Exactly one Admin.** Ownership moves only by offer → accept (the old Admin becomes Member). | Clear accountability; no two owners. |
| D4 | Usernames are **unique** (case-insensitive, via the `usernames` registry) but must stay **renamable** later. | Earlier duplicates were fixed by hand (for example "Name 2"). A profile page with renaming is planned, so the registry must allow "claim new name + release old name". |
| D5 | Members can edit or delete their own receipts and collections for **5 minutes** (it used to be 60, and was lowered on purpose). The Admin can always edit. | Old records stay trustworthy; quick typos can still be fixed. Revisit later if needed. |
| D6 | Hub items (notes, to-do groups, vendors) can be edited or deleted by their creator for **1 hour**, by the Admin always. | Existing behaviour, kept. |

## Receipts and collections
| # | Decision | Why |
|---|---|---|
| D7 | A receipt is **photo + title + amount** (+ optional description, paid by, reimbursement flag), with no line items. | Must be easier than paper, or people won't use it. |
| D8 | **Collections behave like receipts:** adding and deleting are logged, deleted ones go to Trash with Restore and the 30-day purge, and they have a View log. Collections can't be edited (delete and re-add instead). | Money coming in needs the same accountability as money going out. |
| D9 | Collections and refunds get a **date picker** (default today, no future dates). | They were always stamped "now", which gave wrong dates for late entries. |
| D10 | Logs record **who did which action and when**, not the before/after of each field. | Enough to find who to ask about a discrepancy; keeps things simple. |
| D11 | **No "possible duplicate" warning** when adding a receipt. | The owner chose not to have it. |

## Offline and photos
| # | Decision | Why |
|---|---|---|
| D12 | **View offline, edit online.** No offline write queue. | With several people working, a save queued on one phone could sync hours later after someone else re-added it, creating duplicates. Saves must either reach the server or clearly fail. |
| D13 | Photos you've viewed are cached on the device automatically (30 days / 200 files). **No "download for offline" button.** | Downloading every photo to every phone wastes data and Cloudinary bandwidth; most people open only a few receipts. The button is parked in FUTURE. |
| D14 | Photo limit is **2 MB after compression**, checked when picking. | Compressed receipts are about 200–500 KB, so 2 MB is generous and keeps the free tier safe. |
| D15 | The app **never deletes Cloudinary photos.** | Deleting needs the Cloudinary secret, which can't safely be in the app, and the free Firebase plan has no server code. The free quota lasts many years. A laptop cleanup script is in FUTURE. |

## Festivals
| # | Decision | Why |
|---|---|---|
| D16 | Festival list order: **pinned festival on top, then oldest-created → newest.** | The owner's preference. |
| D17 | The hidden `startDate`/`endDate` fields are **dropped** (no longer written; old values ignored). | They appeared nowhere in the UI and were set to "today/today + 7". Only creation time matters. |
| D18 | **Cloning copies only the name and icon** (plus `type`), nothing inside. | A clone is a fresh start each year. Copying chosen checklists from last year is a future idea. |
| D19 | The pinned festival **auto-opens once per app start** (once per page load on the web) and resets on logout. | Already works like this. Verified; it's not a bug. |
| D20 | The year picker shows **2025 → current year + 1**. | The owner started using the app in 2025 and tests multi-year features there. There's no 2025 data at the moment. |

## Trash
| # | Decision | Why |
|---|---|---|
| D21 | Trash shows **festivals, receipts and collections separately.** A deleted festival is one item, showing counts. | A festival's 70 receipts shouldn't flood the Trash. |
| D22 | A receipt or collection **can't be restored while its festival is deleted** ("Restore the festival first"). Restoring a festival restores only items deleted *with* it; individually deleted items stay in Trash. | Restoring an item into a deleted festival made it invisible but still counted in yearly totals. |
| D23 | Permanently deleting a festival also deletes **everything inside it**, including individually deleted items and all logs. | Nothing may survive without its festival. |
| D24 | **30-day automatic purge**, done by the Admin's app at most once a day. Each Trash item shows "deletes in N days". | There's no server to run scheduled jobs on the free plan. If the Admin doesn't open the app, items just wait longer, which is harmless. |

## Locking
| # | Decision | Why |
|---|---|---|
| D25 | **Only the Admin** can lock or unlock a festival. Unlocking is deliberate: type the festival's name and a reason, and it's logged. | Locked records are the final account. Reopening must be rare and traceable. |
| D26 | **Auto-lock after 30 days with no activity** inside the festival (any add, edit, delete or restore of receipts, collections, notes, to-dos or memories). Not by calendar year. | A New Year's event only a few days old must not lock at year-end. Activity is a better signal. |
| D27 | A lock freezes the **whole festival**: receipts, collections, settling, notes, to-dos and memories, for everyone including the Admin (the Admin unlocks first). PDF/CSV export still works. | The owner chose whole-festival locking. |
| D28 | Auto-lock happens **even if money is unsettled.** Everyone sees a lock icon; **only the Admin** also sees "₹X unsettled" (balance ≠ 0 or To Be Paid > 0). Manual lock warns about unsettled money but still allows it. | The Admin handles leftover money; the badge stops it being forgotten. |
| D29 | **No PDF step when locking.** Export is available any time. | Kept simple. |

## Hub
| # | Decision | Why |
|---|---|---|
| D30 | To-dos: **tap to tick, no undo, no confirmation.** Each tick updates only that one item. | Easy to use; per-item updates stop simultaneous ticks wiping each other out. |
| D31 | **Max 2 memory photos per festival**, enforced with a transaction. | Keeps storage small. |
| D32 | One vendor list for everything (the global directory, also shown in each festival's Hub). | Vendors serve several festivals; earlier "per festival" lists were dropped on purpose. |

## Code and process
| # | Decision | Why |
|---|---|---|
| D33 | Unused v2 code (categories, shopping lists, old funds, migration) is **deleted** (T02); git history keeps it. | It confused every change. The owner will rebuild anything needed later. |
| D34 | **Keep on purpose (future skeletons):** festival `type == 'advanced'` and its Schedule tab (`ScheduleTab` in `features/finance/screens/festival/schedule_tab.dart`). | The owner's planned multi-day festival planner. |
| D35 | Big screens are split into one file per section (T11). | Easier and safer future edits. |
| D36 | **Branch per task**, merged with `--no-ff`. All fixes ship together as **v3.9** (annotated tag) after T13. **v4** is reserved for new features. | Professional workflow; one tested release. |
| D37 | v3.9 is a **forced update** (`min_required_version = 3.9.0`). | v3.8 APKs would write the old to-do format and be rejected by the new rules. |
| D38 | Firestore security rules are written **once, at T12**, after the data shape is final. They're published in T13. | Writing them once avoids breaking the app twice. The risk of open writes until then is accepted. |
