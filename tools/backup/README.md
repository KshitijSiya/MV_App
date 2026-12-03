# Backup and restore (Firestore)

These scripts copy the **whole Firestore database** to your laptop, and can put it back.
They are free: they run on your laptop with the Firebase Admin SDK, so they work on the Spark plan.
Firebase's own backups need the paid Blaze plan.

**Back up before T09, before T12, before T13, and once a month.**

## One-time setup

1. **Node.js.** In PowerShell, run `node -v`. If you get an error, install **Node.js LTS** from nodejs.org, then open a new PowerShell window.
2. **Service-account key.** Firebase console → ⚙ Project settings → **Service accounts** → **Generate new private key**.
   Save the file **outside the repo folder**, for example `C:\Users\<you>\Documents\mv_secrets\mv-sa.json`.
   - This key gives full access to the database. Never share it, never put it on WhatsApp or Drive, never commit it.
   - The scripts refuse to run if the key is inside the repo folder.
3. **Install the scripts.** In PowerShell, from the repo folder:
   ```powershell
   cd tools/backup
   npm install
   ```

## Every time: tell the scripts where the key is

In each new PowerShell window, before running a script:

```powershell
$env:MV_SA_KEY="C:\Users\<you>\Documents\mv_secrets\mv-sa.json"
cd tools/backup
```

## Back up

```powershell
npm run backup
```

- Saves to `backups/<YYYY-MM-DD_HHmm>/` at the top of the repo folder. That folder is ignored by git, so it never gets committed.
- Prints a table: documents per collection, the total, the time taken, and roughly how many reads it used.
  A backup uses about **3 reads per document**: one to read it, plus listing calls to find its subcollections.
  With a few hundred documents that is about 1,000–2,000 reads, well under the free 50,000 a day.
- **Then copy the new folder to your private Google Drive folder.** A backup that only lives on the laptop is lost with the laptop.

**Check the backup:** the table should match the app and the Firebase console:
the number of `festivals`, the number of `users`, and for one festival the `festivals/<id>/bills` count
(the expenses shown in the app, plus any deleted ones still in Trash).

If a line says **(parent document missing)**, that collection sits under a document that was permanently deleted
without its subcollections (usually old receipt logs). It is backed up as it is. T09 fixes this for the future.

## Restore

Restore is a **dry run by default**: it only prints what it would write.
`<folder>` is the backup folder's name (for example `2026-12-03_1930`) or its full path.

```powershell
# Dry run: what would be written, per collection
npm run restore -- 2026-12-03_1930

# Dry run, also listing every document ID
npm run restore -- 2026-12-03_1930 --verbose

# Only one collection
npm run restore -- 2026-12-03_1930 --collection festivals/<festivalId>/bills

# One collection and everything under it (for example a bill's logs)
npm run restore -- 2026-12-03_1930 --collection festivals/<festivalId>/bills --recursive

# Really write: add --confirm to any of the above
npm run restore -- 2026-12-03_1930 --collection festivals/<festivalId>/bills --recursive --confirm
```

What a real restore does:
- Writes each document in the backup back under the same ID, **whole**, so it matches the backup exactly.
  If the document exists now, it is replaced, and fields added since the backup are lost.
- **Never deletes anything.** Documents created after the backup stay.
- Writes in batches of 400. One write per document, against the free 20,000 a day.
- Waits 10 seconds before writing to the live database, so you can press **Ctrl+C** if something looks wrong.

Restore the smallest thing that fixes the problem (one collection, not the whole database), and always read the dry run first.
Take a fresh backup before a real restore, so you can undo it.

## Where to keep the files

| What | Where | Never |
|---|---|---|
| Service-account key | `Documents\mv_secrets\` on the laptop | in the repo, on Drive, on WhatsApp |
| Backups | `backups\` in the repo folder (git-ignored), **and** a private Google Drive folder | committed, or shared with anyone |

Backups hold members' emails and phone numbers, so keep the Drive folder private.

## Backup format

One JSON file per collection path, plus `manifest.json` (time, project, file list, counts).

- `festivals.json` holds the collection `festivals`.
- `festivals__<id>__bills.json` holds `festivals/<id>/bills`. Slashes become `__`.

Each file looks like this. Restore reads the real path from `path`, not from the file name.

```json
{
  "path": "festivals/<id>/bills",
  "parentExists": true,
  "count": 12,
  "documents": {
    "<docId>": { "title": "…", "receiptDate": { "__type": "timestamp", "seconds": 1764000000, "nanos": 0 } }
  }
}
```

Special Firestore types are tagged so a restore puts them back exactly:

| Firestore type | In the JSON |
|---|---|
| Timestamp | `{"__type":"timestamp","seconds":…,"nanos":…}` |
| GeoPoint | `{"__type":"geopoint","latitude":…,"longitude":…}` |
| Document reference | `{"__type":"reference","path":"users/…"}` |
| Bytes | `{"__type":"bytes","base64":"…"}` |
| NaN / Infinity | `{"__type":"number","value":"NaN"}` |

`null`, strings, booleans, numbers, arrays and maps are stored as they are.
One known limit: a whole-number decimal (for example `500.0`) comes back as the integer `500`. The app reads amounts as whole numbers either way.

## Testing against the Firestore emulator

If `FIRESTORE_EMULATOR_HOST` is set (for example `127.0.0.1:8080`), both scripts talk to the local emulator instead,
and the key is not needed. Set `MV_PROJECT_ID` to the emulator's project ID if it isn't `mvmm-app`.
The scripts print **EMULATOR** or **LIVE project** at the top, so you always know which one you are using.
