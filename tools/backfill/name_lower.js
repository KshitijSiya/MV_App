'use strict';

// T08 backfill: sets `nameLower` (the name, trimmed and lower-cased) on every
// festival that is missing it or has a stale value. The app uses it to find
// the same festival in other years with a server-side query.
//
// Usage (PowerShell, from the repo folder, after `npm install` in tools/backup):
//   $env:MV_SA_KEY="C:\...\mv-sa.json"
//   node tools/backfill/name_lower.js            dry run: prints what it would change
//   node tools/backfill/name_lower.js --confirm  really writes
//
// Reads: one per festival. Writes: one per festival that needs a change.
// Safe to run again: festivals that are already right are skipped.

const { initFirestore, fail } = require('../backup/common');

const BATCH_SIZE = 400;

function nameLowerOf(name) {
  return String(name ?? '').trim().toLowerCase();
}

async function main() {
  const args = process.argv.slice(2);
  const unknown = args.filter((a) => a !== '--confirm');
  if (unknown.length) fail(`Unknown option(s): ${unknown.join(' ')}\nUsage: node tools/backfill/name_lower.js [--confirm]`);
  const confirm = args.includes('--confirm');

  const { db, target } = initFirestore();
  console.log(`\nTarget: ${target}`);
  console.log(confirm ? 'Mode: WRITE (--confirm)\n' : 'Mode: dry run (add --confirm to write)\n');

  const snap = await db.collection('festivals').get();
  const changes = [];
  let alreadyOk = 0;
  for (const doc of snap.docs) {
    const data = doc.data();
    const want = nameLowerOf(data.name);
    if (data.nameLower === want) {
      alreadyOk++;
      continue;
    }
    changes.push({ ref: doc.ref, id: doc.id, name: data.name, year: data.year, from: data.nameLower, to: want });
  }

  for (const c of changes) {
    const from = c.from === undefined ? '(missing)' : JSON.stringify(c.from);
    console.log(`  ${c.id}  ${c.year ?? '?'}  ${JSON.stringify(c.name)}: nameLower ${from} -> ${JSON.stringify(c.to)}`);
  }
  console.log(`\nFestivals: ${snap.size}, already correct: ${alreadyOk}, to update: ${changes.length}`);

  if (!changes.length) {
    console.log('Nothing to do.\n');
    return;
  }
  if (!confirm) {
    console.log('Dry run only: nothing was written. Run again with --confirm to write.\n');
    return;
  }

  for (let i = 0; i < changes.length; i += BATCH_SIZE) {
    const batch = db.batch();
    for (const c of changes.slice(i, i + BATCH_SIZE)) batch.update(c.ref, { nameLower: c.to });
    await batch.commit();
  }
  console.log(`Updated ${changes.length} festival(s).\n`);
}

main().catch((e) => fail(e.stack || String(e)));
