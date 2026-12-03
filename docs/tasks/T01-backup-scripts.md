# T01 — Backup & restore scripts

**Branch:** `task/t01-backup` · **Depends on:** T00 · **App code changes:** none

## Goal
Give the owner a free, one-command way to back up the **entire Firestore database** to their laptop, and to restore it, before any later task touches the data.

## Background
- The project is on Firebase's free Spark plan. Managed backups, point-in-time recovery and `gcloud firestore export` all need the paid Blaze plan.
- Code is safe in git, rules have version history in the console, and indexes can be rebuilt. **The data has no backup at all.**
- The repo is **public**, so the key and the backups must never be committed.
- Collections today:
  - top level: `users`, `usernames`, `app_config`, `festivals`, `vendors`, `member_contacts`
  - under each festival: `bills` (each with `logs`), `funds` (each may have `logs`), `notes`, `todos`, `memories`

## Decisions that apply
CONVENTIONS §14 (secrets) · DECISIONS D36 (branch per task).

## Steps
1. Create `tools/backup/` as a small Node.js project:
   - `package.json` with dependency `firebase-admin`, plus scripts `backup` and `restore`.
   - `common.js`:
     - load the service-account key from the path in env var **`MV_SA_KEY`**
     - fail clearly if it's missing or points inside the repo folder
     - set up the Admin SDK
2. `backup.js`:
   - Walk **every** top-level collection (`db.listCollections()`) and, recursively, every subcollection of every document (`doc.ref.listCollections()`).
   - Write to `<repo>/backups/<YYYY-MM-DD_HHmm>/`, one JSON file per collection path (for example `festivals.json`, `festivals__<id>__bills.json`), or one nested JSON. Pick whichever keeps restore simple, and document it.
   - Keep the special types so a restore is exact:
     - Timestamp → `{"__type":"timestamp","seconds":…,"nanos":…}`
     - GeoPoint and DocumentReference → tagged the same way, if present
     - `null`, arrays and maps unchanged
   - Print a summary table: documents per collection path, total documents, total time.
   - Read cost is one read per document, a few hundred in total. Mention this in the output.
3. `restore.js`:
   - Takes a backup folder.
   - **Dry run by default:** prints what would be written, per collection.
   - `--collection <path>` limits it to one collection path (and its subcollections with `--recursive`).
   - Writes only with `--confirm`. Uses batches of 400. Converts the tagged types back. Never deletes anything.
4. `tools/backup/README.md`: plain-language steps for the owner (below), how to run backup, dry-run restore and real restore, and where to keep the files.
5. `.gitignore`: add
   - `backups/`
   - `tools/**/node_modules/`
   - `*service-account*.json`
   - `*-firebase-adminsdk-*.json`
   - `android/key.properties`
   - `*.jks`
   - `.env*`

   Check none of these are tracked already: `git ls-files`.
6. Add the README's run commands to `CLAUDE.md` → Folder map line for `tools/` (one short line).

## User actions (the owner does these)
1. Install **Node.js LTS** if `node -v` doesn't work.
2. Firebase console → ⚙ Project settings → **Service accounts** → **Generate new private key**. Save it **outside the repo**, for example `C:\Users\<you>\Documents\mv_secrets\mv-sa.json`. Never share or commit it.
3. In PowerShell:
   ```powershell
   $env:MV_SA_KEY="C:\Users\<you>\Documents\mv_secrets\mv-sa.json"
   ```
   then `cd tools/backup; npm install; npm run backup`.
4. Copy the new `backups/<date>` folder to a private Google Drive folder.
5. From now on, run a backup **before T09, before T12, before T13, and monthly**.

## Verification
- The summary counts match the Firebase console: number of festivals, users, and bills in one festival (the expenses count shown in the app, plus any deleted ones).
- `npm run restore -- <folder>` (dry run) lists the documents and writes nothing.
- `git status` shows no backup or key files; `git check-ignore backups/x.json` confirms they're ignored.
- Optional: restore one harmless collection into the **Firestore emulator** to prove the round trip, if the emulator is set up.

## Done when
The owner has a working backup on their laptop and Drive, restore is proven in dry-run mode, the README explains it, and nothing sensitive is tracked by git. ROADMAP updated, including a User actions log line.
