# Backfill scripts

One-off scripts that fix up existing data after an app change. They run on your laptop with the
Firebase Admin SDK, reusing the setup from `tools/backup` (see its README):

- `npm install` once in `tools/backup` (the backfill scripts use its packages).
- `$env:MV_SA_KEY` set to the service-account key path in each new PowerShell window.

Every script is a **dry run by default**: it prints what it would change. Add `--confirm` to write.
Take a backup first (`npm run backup` in `tools/backup`).

## `name_lower.js` (T08)

Sets `nameLower` (the festival name, trimmed and lower-cased) on every festival that is missing it.
The festival screen's year switcher uses it to find the same festival in other years.
Festivals created or renamed in v3.9 already have it.

```powershell
# from the repo folder
node tools/backfill/name_lower.js            # dry run
node tools/backfill/name_lower.js --confirm  # write
```

Costs one read per festival and one write per festival changed. Safe to run again.
