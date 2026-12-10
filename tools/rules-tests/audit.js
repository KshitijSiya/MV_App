'use strict';

// T12 data audit: finds existing documents that the new firestore.rules
// would treat differently from the app, so they can be fixed BEFORE the rules
// are published (T13). Read-only: it never writes.
//
// Usage (PowerShell, from the repo folder, after `npm install` in tools/backup):
//   $env:MV_SA_KEY="C:\...\mv-sa.json"
//   node tools/rules-tests/audit.js
//
// It prints two lists:
//   BLOCKING  a legitimate app action on this doc would be refused by the rules
//   NOTE      allowed, but worth knowing (old data the rules handle on purpose)
// Ids are printed, never names, emails or phone numbers (the output may be
// pasted into a chat).
//
// Cost: reads every document once (a one-off; fine for this app's size).

const { initFirestore } = require('../backup/common');
// firebase-admin comes from tools/backup (run `npm install` there).
const { Timestamp } = require('module').createRequire(require.resolve('../backup/common'))('firebase-admin/firestore');

const ROLES = ['Admin', 'Member', 'Viewer'];
const KNOWN_TOP = ['users', 'usernames', 'app_config', 'festivals', 'vendors', 'member_contacts'];
const KNOWN_APP_CONFIG = ['settings', 'maintenance', 'admin_transfer'];
const FESTIVAL_SUBS = ['bills', 'funds', 'notes', 'todos', 'memories', 'logs'];
const MEMORY_SLOTS = ['slot1', 'slot2'];
const AUTO_LOCK_MS = 30 * 24 * 60 * 60 * 1000; // AppLimits.autoLockInactivityDays

const blocking = [];
const notes = [];
const block = (path, msg) => blocking.push(`${path}: ${msg}`);
const note = (path, msg) => notes.push(`${path}: ${msg}`);

const isTs = (v) => v instanceof Timestamp;
const isInt = (v) => Number.isInteger(v);

async function main() {
  const { db, target } = initFirestore();
  console.log(`\nTarget: ${target}`);
  console.log('Mode: read-only audit\n');

  // --- Top-level collections ---------------------------------------------
  const top = (await db.listCollections()).map((c) => c.id);
  for (const id of top) {
    if (!KNOWN_TOP.includes(id)) note(id, 'collection has no rule: nobody can read or write it from the app (old data?)');
  }

  // --- users ---------------------------------------------------------------
  const users = await db.collection('users').get();
  const roleOf = {};
  let admins = 0;
  for (const u of users.docs) {
    const d = u.data();
    roleOf[u.id] = d.role;
    if (!ROLES.includes(d.role)) block(u.ref.path, `role is ${JSON.stringify(d.role)}; the rules treat this user as a Viewer`);
    if (d.role === 'Admin') admins++;
    if (d.uid !== undefined && d.uid !== u.id) note(u.ref.path, 'uid field differs from the doc id (never changes, so harmless)');
    if (d.uid === undefined) note(u.ref.path, 'no uid field (harmless)');
  }
  if (admins !== 1) block('users', `${admins} Admins; there must be exactly one (D3)`);

  // --- usernames -----------------------------------------------------------
  const usernames = await db.collection('usernames').get();
  const claimed = new Set();
  for (const n of usernames.docs) {
    const uid = n.data().uid;
    if (typeof uid !== 'string' || !uid) block(n.ref.path, 'no uid: only the Admin can delete it (renaming would fail)');
    else {
      claimed.add(uid);
      if (!roleOf[uid]) note(n.ref.path, 'belongs to a uid with no users doc');
    }
  }
  for (const u of users.docs) {
    if (!claimed.has(u.id)) note(u.ref.path, 'has no usernames entry (a later rename would have no old name to release)');
  }

  // --- app_config ----------------------------------------------------------
  const config = await db.collection('app_config').get();
  for (const c of config.docs) {
    if (!KNOWN_APP_CONFIG.includes(c.id)) note(c.ref.path, 'not writable by anyone under the new rules');
  }
  const transfer = config.docs.find((c) => c.id === 'admin_transfer');
  if (transfer) note(transfer.ref.path, 'an ownership offer is pending');

  // --- festivals -----------------------------------------------------------
  const festivals = await db.collection('festivals').get();
  const festivalIds = new Set();
  const now = Date.now();
  for (const f of festivals.docs) {
    festivalIds.add(f.id);
    const d = f.data();
    if (!isTs(d.createdAt)) note(f.ref.path, 'createdAt is not a timestamp');
    if (d.lastActivityAt === undefined) {
      note(f.ref.path, 'no lastActivityAt yet (run tools/backfill/last_activity.js at T13); counts from createdAt');
    } else if (d.lastActivityAt !== null && !isTs(d.lastActivityAt)) {
      block(f.ref.path, 'lastActivityAt is not a timestamp: the rules and the app disagree about its lock');
    }
    if (d.isLocked !== undefined && typeof d.isLocked !== 'boolean') block(f.ref.path, 'isLocked is not true/false');
    if (d.isDeleted !== true) {
      const start = isTs(d.lastActivityAt) ? d.lastActivityAt : d.createdAt;
      const clock = Math.max(isTs(start) ? start.toMillis() : 0, isTs(d.unlockedAt) ? d.unlockedAt.toMillis() : 0);
      if (d.isLocked === true) note(f.ref.path, 'locked by the Admin');
      else if (clock && now - clock > AUTO_LOCK_MS) note(f.ref.path, 'auto-locked (no activity for 30 days); the Admin can unlock it');
    }
  }

  // --- festival subcollections (collection groups) -------------------------
  const itemPaths = new Set(); // every festivals/{f}/bills|funds/{id}
  const logsUnderItems = []; // every festivals/{f}/bills|funds/{id}/logs/{l}
  for (const sub of FESTIVAL_SUBS) {
    const snap = await db.collectionGroup(sub).get();
    for (const doc of snap.docs) {
      const parts = doc.ref.path.split('/');
      if (sub === 'logs' && parts.length === 6 && parts[0] === 'festivals' && ['bills', 'funds'].includes(parts[2])) {
        logsUnderItems.push(doc);
        continue;
      }
      // festivals/{f}/{sub}/{id} only.
      if (parts.length !== 4 || parts[0] !== 'festivals') continue;
      if (sub === 'bills' || sub === 'funds') itemPaths.add(doc.ref.path);
      const fid = parts[1];
      const d = doc.data();
      if (!festivalIds.has(fid)) {
        block(doc.ref.path, 'its festival doc is gone: the rules need the festival, so this can never be purged from the app');
        continue;
      }
      if (sub === 'logs') continue;

      if (sub === 'bills' || sub === 'funds') {
        const amountField = sub === 'bills' ? 'totalAmount' : 'amount';
        if (!isInt(d[amountField])) note(doc.ref.path, `${amountField} is not a whole number (${d[amountField]}); an edit saves it as one`);
        if (typeof d.createdBy !== 'string' || !d.createdBy) note(doc.ref.path, 'no createdBy: only the Admin can edit or delete it');
        if (!isTs(d.createdAt)) note(doc.ref.path, 'no server createdAt: only the Admin can edit or delete it');
        if (typeof d.isDeleted !== 'boolean') block(doc.ref.path, 'isDeleted missing: hidden from the dashboard, Trash and the purge');
        if (d.festivalId !== undefined && d.festivalId !== fid) note(doc.ref.path, 'festivalId field differs from its festival');
      } else {
        if (typeof d.createdBy !== 'string' || !d.createdBy) note(doc.ref.path, 'no createdBy: only the Admin can edit or delete it');
        if (sub === 'todos') {
          const items = d.items;
          if (Array.isArray(items)) note(doc.ref.path, 'old array to-do list; converted to the map on its first change');
          else if (items === undefined || items === null || typeof items !== 'object') {
            block(doc.ref.path, 'items is neither a map nor a list: nobody can tick it');
          }
        }
        if (sub === 'memories' && !MEMORY_SLOTS.includes(doc.id)) {
          note(doc.ref.path, 'old auto-id memory: counts towards the 2, can be deleted, frees no slot');
        }
      }
    }
  }

  // Logs under receipts and collections whose parent is gone.
  const orphanLogs = new Map();
  for (const l of logsUnderItems) {
    const parentPath = l.ref.path.split('/').slice(0, 4).join('/');
    if (!itemPaths.has(parentPath)) orphanLogs.set(parentPath, (orphanLogs.get(parentPath) || 0) + 1);
  }
  for (const [parentPath, count] of orphanLogs) {
    note(parentPath, `${count} log(s) left without their receipt/collection (the Admin can still delete logs)`);
  }

  // --- vendors -------------------------------------------------------------
  const vendors = await db.collection('vendors').get();
  for (const v of vendors.docs) {
    if (typeof v.data().createdBy !== 'string' || !v.data().createdBy) note(v.ref.path, 'no createdBy: only the Admin can delete it');
  }

  // --- report --------------------------------------------------------------
  console.log(`Checked: ${users.size} users, ${usernames.size} usernames, ${festivals.size} festivals, ${vendors.size} vendors.\n`);
  console.log(`BLOCKING (${blocking.length})`);
  for (const b of blocking) console.log(`  - ${b}`);
  if (!blocking.length) console.log('  none');
  console.log(`\nNOTES (${notes.length})`);
  for (const n of notes) console.log(`  - ${n}`);
  if (!notes.length) console.log('  none');
  console.log('');
  process.exit(blocking.length ? 2 : 0);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
