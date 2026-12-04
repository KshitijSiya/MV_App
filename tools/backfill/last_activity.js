'use strict';

// T10 backfill: sets `lastActivityAt` on festivals, so the 30-day auto-lock
// (D26) counts from the festival's real last activity.
//
// For each festival it takes the newest `createdAt` / `updatedAt` /
// `deletedAt` across its receipts (bills), collections (funds), notes,
// to-dos and memories, else the festival's own `createdAt`. A festival is
// updated only when that time is newer than its current `lastActivityAt`
// (or it has none), so running it again, or after the app has started
// writing `lastActivityAt` itself, never moves a festival backwards.
//
// Usage (PowerShell, from the repo folder, after `npm install` in tools/backup):
//   $env:MV_SA_KEY="C:\...\mv-sa.json"
//   node tools/backfill/last_activity.js            dry run: prints what it would change
//   node tools/backfill/last_activity.js --confirm  really writes
//
// Reads: every festival and every document in those five subcollections
// (a one-off; fine for this app's size). Writes: one per festival changed.

const { initFirestore, fail } = require('../backup/common');

const BATCH_SIZE = 400;
const SUBCOLLECTIONS = ['bills', 'funds', 'notes', 'todos', 'memories'];
const TIME_FIELDS = ['createdAt', 'updatedAt', 'deletedAt'];
const AUTO_LOCK_DAYS = 30; // AppLimits.autoLockInactivityDays

/** A stored time as a JS Date, or null. Accepts Firestore Timestamps, Dates, millis and ISO strings. */
function toDate(value) {
  if (value == null) return null;
  if (typeof value.toDate === 'function') return value.toDate();
  if (value instanceof Date) return value;
  if (typeof value === 'number') return new Date(value);
  if (typeof value === 'string') {
    const d = new Date(value);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  return null;
}

function newest(a, b) {
  if (!a) return b;
  if (!b) return a;
  return b > a ? b : a;
}

function fmt(d) {
  return d ? d.toISOString().replace('T', ' ').slice(0, 16) : '(missing)';
}

async function main() {
  const args = process.argv.slice(2);
  const unknown = args.filter((a) => a !== '--confirm');
  if (unknown.length) fail(`Unknown option(s): ${unknown.join(' ')}\nUsage: node tools/backfill/last_activity.js [--confirm]`);
  const confirm = args.includes('--confirm');

  const { db, target } = initFirestore();
  console.log(`\nTarget: ${target}`);
  console.log(confirm ? 'Mode: WRITE (--confirm)\n' : 'Mode: dry run (add --confirm to write)\n');

  const now = new Date();
  const festivals = await db.collection('festivals').get();
  const changes = [];
  let alreadyOk = 0;

  for (const doc of festivals.docs) {
    const data = doc.data();
    let latest = null;
    for (const sub of SUBCOLLECTIONS) {
      const snap = await doc.ref.collection(sub).get();
      for (const child of snap.docs) {
        const c = child.data();
        for (const field of TIME_FIELDS) latest = newest(latest, toDate(c[field]));
      }
    }
    if (!latest) latest = toDate(data.createdAt);
    const current = toDate(data.lastActivityAt);

    if (!latest || (current && current >= latest)) {
      alreadyOk++;
      continue;
    }
    const idleDays = Math.floor((now - latest) / 86400000);
    changes.push({ ref: doc.ref, id: doc.id, name: data.name, year: data.year, from: current, to: latest, idleDays });
  }

  for (const c of changes) {
    const lockNote = c.idleDays > AUTO_LOCK_DAYS ? `  -> shows LOCKED (${c.idleDays} days idle)` : `  (${c.idleDays} days idle)`;
    console.log(`  ${c.id}  ${c.year ?? '?'}  ${JSON.stringify(c.name)}: lastActivityAt ${fmt(c.from)} -> ${fmt(c.to)}${lockNote}`);
  }
  console.log(`\nFestivals: ${festivals.size}, already up to date: ${alreadyOk}, to update: ${changes.length}`);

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
    for (const c of changes.slice(i, i + BATCH_SIZE)) batch.update(c.ref, { lastActivityAt: c.to });
    await batch.commit();
  }
  console.log(`Updated ${changes.length} festival(s).\n`);
}

main().catch((e) => fail(e.stack || String(e)));
