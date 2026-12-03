# Parked ideas (not part of v3.9)

Don't build these unless the owner asks. When one is picked up, give it a proper task file first.

## Planned for v4 and later
- **Multi-society version.** Each society gets its own private space (for example `societies/{societyId}/festivals/...`), with a membership and role per user per society. A **"Pending" role with Admin approval** is added for new sign-ups (see DECISIONS D1). Avoid anything in v3.x that makes this move harder.
- **Profile page with username renaming.** Registry flow, in one batch: claim `usernames/{new}`, delete `usernames/{old}`, update `users/{uid}.username`. The rules in T12 already allow create-own and delete-own.
- **Copy checklists from last year.** When cloning or creating a festival, pick which to-do groups to copy from the same festival last year (not all of them).
- **Advanced (multi-day) festival planner.** The Schedule tab skeleton for `type == 'advanced'` is kept for this.
- **Year-over-year comparison.** Compare the same festival across years. Optionally an expense **category** chip (Sound/Banjo, Decoration, Prasad, Transport, Fireworks…) so totals can be compared by category, to plan budgets and negotiate with vendors. The existing "same festival in other years" switcher is the starting point.
- **"Close festival" polish.** Final statement PDF with receipt thumbnails as the hand-over document for management (export already exists; locking is in v3.9).

## Maintenance tools
- **Cloudinary cleanup script (laptop).** List every image in the `receipts/` and `memories/` folders and delete the ones no Firestore document references any more. It uses the Cloudinary API secret, which must stay on the laptop and never go in the repo. Run about once a year. Not urgent: the free quota (about 25 GB) lasts many years at 200–500 KB per photo.
- **"Save this festival's photos offline (≈ N MB)" button.** Only if people ask for it (see DECISIONS D13).
- **Firebase scheduled backups.** Only if the project ever moves to the paid Blaze plan. Until then, use `tools/backup`.

## Play Store release
- Change `applicationId` from `com.example.mv_app` (Play rejects `com.example`). Existing users must reinstall once; their data is safe in the cloud.
- App Check: either set up Play Integrity properly, or remove the debug provider from `main.dart` (it currently protects nothing).
- Privacy policy page, Data Safety form, and **in-app account deletion** (Play requires it when accounts can be created).
- New personal developer accounts must run a closed test with testers for about two weeks before going public. Check Play's current tester count. The $25 one-time developer account can publish other apps too.
- Upgrade Flutter/Firebase dependencies to meet Play's target-SDK deadlines.
- Back up `android/app/upload-keystore.jks` and `android/key.properties` somewhere safe and private. If they're lost, the sideloaded APK can't be updated.

## Housekeeping
- Delete the stale remote branch `origin/master` (check with the owner first that nothing is on it).
- Optional: create GitHub Releases from tags and attach the APK, for one stable download place.
- An "architecture & design decisions" guide for demos or interviews (how a receipt goes from camera to database, why online-only saves, why activity-based locking, why the rules matter).
