# T13 — Release v3.9 "Fixes & hardening"

**Branch:** `task/t13-release` · **Depends on:** T12 · This is the **only** task that deploys.

## Goal
Ship everything from T01–T12 as **v3.9**: website + APK. v3.9 is a **forced update**. Then publish the security rules, test as all three roles (`docs/TESTING.md`, "After T13"), and tag the release.

## Background
- Current live version is v3.8: website on Firebase Hosting, APK shared over WhatsApp and through `app_config/settings.update_url`.
- `UpdateChecker` reads `app_config/settings`: `latest_version` (soft prompt) and `min_required_version` (forced).
- **Why forced (D37):** v3.8 APKs would write to-dos as an array (overwriting T07's map format), write phone-clock timestamps, and be rejected by the new rules. Every user must be on 3.9 before the rules are published.
- Rules publish with `firebase deploy --only firestore:rules`. The console keeps old versions for one-click rollback.
- Version numbers: `pubspec.yaml` `version: 3.8.0` → `3.9.0+<next build number>`. Also the profile screen's About text ("Version: v3.8 …" in `profile_screen.dart`; take the version from `package_info_plus` if not already).
- Previous release commits look like "Release v3.8: …". Tags v3.6+ are annotated.

## Decisions that apply
D36 (one release, annotated tag `v3.9`; v4 = new features) · D37 (forced update) · D38 (rules published here) · CONVENTIONS §16.

## Steps (in this order)
1. **Pre-flight:**
   - all T01–T12 rows ✅ in ROADMAP
   - `main` up to date and clean
   - `flutter analyze` clean
   - `flutter test` (if tests exist)
   - the rules tests in `tools/rules-tests` pass
   - `docs/TESTING.md` Parts A (emulator) and B (live) are ticked, and anything that failed is fixed
2. **Owner: backup** (`tools/backup`) and copy it to Drive.
3. **Indexes:** `firebase deploy --only firestore:indexes` (answer **No** to deleting others). Wait for "Enabled".
4. **Backfills** (owner runs, dry run first, then `--confirm`):
   - `tools/backfill/name_lower.js` (T08) if not already done
   - `tools/backfill/last_activity.js` (T10)
   - any backfill the T12 audit asked for
5. **Version bump:** `pubspec.yaml` → `3.9.0+N`; About text → v3.9 (and date). Commit on the branch.
6. **Website:** `flutter build web --release` → `firebase deploy --only hosting`. Open `mvmm-app.web.app` (hard refresh) and check the version in About.
7. **APK:**
   - `flutter build apk --release` (signed with the existing keystore through `android/key.properties`; never commit them)
   - owner uploads the APK to the usual download place, and/or as a GitHub Release asset on the `v3.9` tag (step 12)
8. **Owner: Firestore console → `app_config/settings`:**
   - `latest_version` = `3.9.0`
   - `min_required_version` = `3.9.0`
   - `update_url` = the new APK link
   - `update_message` = a short message, for example "v3.9: fixes and safety improvements. Please update."
9. Wait until the committee confirms they've updated (the forced prompt blocks v3.8 anyway).
10. **Publish rules:** `firebase deploy --only firestore:rules`.
    - **If anything breaks:** Firebase console → Firestore → Rules → history → restore the previous version (one click), then investigate.
11. **Smoke test on the live system** as Admin, Member and Viewer, on web and APK:
    - log in; the dashboard totals are right
    - add a receipt with a photo and a collection with a past date (Member, test festival); edit within 5 minutes; edit after 5 minutes blocked
    - Viewer can't add
    - offline banner and blocked saves; viewed photos visible offline
    - to-do tick on two devices
    - Trash: delete/restore a test receipt
    - lock/unlock a test festival
    - export PDF
    - admin transfer offer → decline (don't actually transfer)
    - Admin-only `app_config` is protected: try editing it as Member through the console's Rules Playground → denied

    Clean up test data via Trash → Delete forever.
12. **Git:**
    - commit `Release v3.9: Fixes & hardening (backup tooling, online-only saves, offline viewing, atomic logs, Trash overhaul, festival locking, read-cost fixes, security rules)` + attribution
    - merge `--no-ff` to main
    - `git tag -a v3.9 -m "v3.9 — Fixes & hardening"`
    - `git push origin main v3.9`
    - optional: create a GitHub Release from `v3.9` with the APK attached and short notes
13. **Docs:** ROADMAP (all ✅, User actions log), README version mention if any, and a "What's new in v3.9" section in README for the committee (plain language).

## User actions summary
Backup · deploy indexes (or allow the session to) · run backfills · upload APK · update `app_config/settings` · confirm everyone updated · watch for problems after the rules publish · smoke test with Member and Viewer test accounts.

## Done when
v3.9 is live on web and APK, everyone is forced onto it, the rules are published and verified, `v3.9` is tagged and pushed, and the ROADMAP is complete. v4 planning can start (see FUTURE).
