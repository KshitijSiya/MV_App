'use strict';

// Resets the LOCAL Auth + Firestore emulators and fills them with test
// accounts and pre-aged test festivals, for the pre-release test checklist
// (docs/TESTING.md) and the rules click-through (T12).
//
// Refuses to run unless both emulator hosts are set, so it can never touch
// the live project. Running it again wipes the emulators and starts over.
//
// Usage: see README.md ("Click-through on the emulator").
//
// Test accounts (emulator only, password for all: test1234):
//   admin@test.local    TestAdmin    Admin
//   member@test.local   TestMember   Member
//   member2@test.local  TestMember2  Member
//   viewer@test.local   TestViewer   Viewer
//
// Every festival name ends in "Test" so nothing looks like real data. What
// each one is for is listed in docs/TESTING.md ("Seeded test data").

const { createRequire } = require('module');
const req = createRequire(require.resolve('../backup/common')); // packages from tools/backup
const admin = req('firebase-admin');
const { FieldValue, Timestamp } = req('firebase-admin/firestore');

const PROJECT_ID = process.env.MV_PROJECT_ID || 'mvmm-app';
const PASSWORD = 'test1234';
const ACCOUNTS = [
  { uid: 'admin', email: 'admin@test.local', username: 'TestAdmin', role: 'Admin' },
  { uid: 'member', email: 'member@test.local', username: 'TestMember', role: 'Member' },
  { uid: 'member2', email: 'member2@test.local', username: 'TestMember2', role: 'Member' },
  { uid: 'viewer', email: 'viewer@test.local', username: 'TestViewer', role: 'Viewer' },
];
const NAME = Object.fromEntries(ACCOUNTS.map((a) => [a.uid, a.username]));

const MIN = 60 * 1000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;

async function resetEmulators() {
  const fs = process.env.FIRESTORE_EMULATOR_HOST;
  const au = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const r1 = await fetch(`http://${fs}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`, { method: 'DELETE' });
  const r2 = await fetch(`http://${au}/emulator/v1/projects/${PROJECT_ID}/accounts`, { method: 'DELETE' });
  if (!r1.ok || !r2.ok) throw new Error(`Could not reset the emulators (${r1.status}, ${r2.status}). Are they running?`);
}

async function main() {
  if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
    console.error('Set FIRESTORE_EMULATOR_HOST and FIREBASE_AUTH_EMULATOR_HOST (the emulators) first. Refusing to run.');
    process.exit(1);
  }
  await resetEmulators();

  admin.initializeApp({ projectId: PROJECT_ID });
  const db = admin.firestore();
  const auth = admin.auth();
  const now = Date.now();
  const ago = (ms) => Timestamp.fromMillis(now - ms);
  const Y = new Date().getFullYear();

  // --- Accounts ------------------------------------------------------------
  for (const a of ACCOUNTS) {
    await auth.createUser({ uid: a.uid, email: a.email, password: PASSWORD, emailVerified: true });
  }

  let batch = db.batch();
  let pending = 0;
  const set = (path, data) => {
    batch.set(db.doc(path), data);
    pending++;
  };
  const flush = async () => {
    if (pending) await batch.commit();
    batch = db.batch();
    pending = 0;
  };

  for (const a of ACCOUNTS) {
    set(`users/${a.uid}`, {
      uid: a.uid, email: a.email, username: a.username, role: a.role,
      createdAt: ago(200 * DAY), preferences: { darkMode: false },
    });
    set(`usernames/${a.username.toLowerCase()}`, { uid: a.uid, username: a.username, createdAt: ago(200 * DAY) });
  }

  set('app_config/settings', {
    latest_version: '3.8.0', min_required_version: '1.0.0', update_message: '', update_url: 'https://example.com/app.apk',
  });
  // Purge last ran yesterday, so the Admin's first sign-in runs it (T09).
  set('app_config/maintenance', { lastPurgeAt: ago(DAY) });

  // --- Helpers -------------------------------------------------------------
  const festival = (id, name, year, { created, activity, ...extra }) =>
    set(`festivals/${id}`, {
      id, name, nameLower: name.trim().toLowerCase(), year, type: 'simple', iconName: 'event',
      isPinned: false, isDeleted: false, createdBy: 'admin',
      createdAt: ago(created),
      ...(activity === undefined ? {} : { lastActivityAt: ago(activity) }),
      ...extra,
    });

  const log = (parent, id, action, by, when, extra = {}) =>
    set(`${parent}/logs/${id}`, { action, changedBy: by, changedByUsername: NAME[by], timestamp: ago(when), ...extra });

  // A receipt + its 'created' log (+ 'deleted' log when deleted).
  const bill = (fid, id, title, amount, by, created, opts = {}) => {
    const { year = Y, reimb = false, deleted = null, reason = 'individual', legacyDelete = false, noCreatedAt = false } = opts;
    const path = `festivals/${fid}/bills/${id}`;
    set(path, {
      id, festivalId: fid, title, totalAmount: amount, receiptDate: ago(created), description: '',
      createdBy: by, receiptUrl: null, storagePath: null, imageUrl: null,
      isDeleted: deleted !== null || legacyDelete, year,
      ...(noCreatedAt ? {} : { createdAt: ago(created) }),
      updatedAt: ago(deleted ?? created), lastEditedBy: null, paidBy: reimb ? NAME[by] : '', isReimbursement: reimb,
      deletedBy: deleted !== null ? NAME.admin : null,
      deletedAt: deleted !== null ? ago(deleted) : null,
      ...(deleted !== null ? { deleteReason: reason } : {}),
    });
    log(path, 'l1', 'created', by, created);
    if (deleted !== null) log(path, 'l2', 'deleted', 'admin', deleted);
  };

  // A collection (negative = refund) + its logs.
  const fund = (fid, id, amount, from, by, created, opts = {}) => {
    const { year = Y, deleted = null, reason = 'individual' } = opts;
    const path = `festivals/${fid}/funds/${id}`;
    set(path, {
      id, festivalId: fid, amount, dateReceived: ago(created), year, createdBy: by, isDeleted: deleted !== null,
      createdAt: ago(created), updatedAt: ago(deleted ?? created), lastEditedBy: null,
      receivedFrom: from, handledBy: NAME[by],
      ...(deleted !== null ? { deletedAt: ago(deleted), deletedBy: NAME.admin, deleteReason: reason } : {}),
    });
    log(path, 'l1', 'created', by, created);
    if (deleted !== null) log(path, 'l2', 'deleted', 'admin', deleted);
  };

  const todoItems = (by, created, texts) =>
    Object.fromEntries(texts.map((text, i) => [`i${i}`, {
      text, isDone: false, createdBy: by, creatorName: NAME[by], completedByName: '', createdAt: ago(created), order: i,
    }]));

  // =========================================================================
  // THIS YEAR
  // =========================================================================

  // 1. Ganesh Test: the main active festival (pinned). Budget, logs, hub.
  //    Live totals: collections 11,500 · cash spent 4,450 · to be paid 1,500 · balance 7,050.
  festival('ganesh', 'Ganesh Test', Y, { created: 60 * DAY, activity: 2 * HOUR, isPinned: true });
  fund('ganesh', 'c1', 10000, 'Society management', 'admin', 10 * DAY);
  fund('ganesh', 'c2', 2500, 'Wing B residents', 'member', 6 * MIN); // Member's own, just past 5 min
  fund('ganesh', 'c3', -1000, 'Society management', 'admin', 3 * DAY); // refund
  fund('ganesh', 'c4', 400, 'Wrong entry', 'member', 3 * DAY, { deleted: 2 * DAY }); // in Trash
  bill('ganesh', 'r1', 'Decorations', 3200, 'admin', 5 * DAY);
  bill('ganesh', 'r2', 'Flowers', 800, 'member', 6 * MIN); // Member's own, just past 5 min
  bill('ganesh', 'r3', 'Sweets (To Be Paid)', 1500, 'member', 1 * DAY, { reimb: true });
  bill('ganesh', 'r4', 'Old banner (deleted 5 days ago)', 700, 'member', 7 * DAY, { deleted: 5 * DAY });
  bill('ganesh', 'r5', 'Expired receipt (deleted 31 days ago)', 300, 'member', 35 * DAY, { deleted: 31 * DAY });
  bill('ganesh', 'r6', 'Legacy delete (no deletedAt)', 250, 'member', 20 * DAY, { legacyDelete: true });
  bill('ganesh', 'r7', 'Pre-v3.9 receipt (no createdAt)', 450, 'member2', 25 * DAY, { noCreatedAt: true });
  set('festivals/ganesh/notes/n1', {
    title: 'Budget plan (2 h old, by TestMember)', content: 'Ask management for 12,000.', createdBy: 'member',
    creatorName: NAME.member, createdAt: ago(2 * HOUR), updatedAt: ago(2 * HOUR),
  });
  set('festivals/ganesh/notes/n2', {
    title: 'Sound system (by TestMember2)', content: 'Book by Friday.', createdBy: 'member2',
    creatorName: NAME.member2, createdAt: ago(3 * DAY), updatedAt: ago(3 * DAY),
  });
  set('festivals/ganesh/todos/t1', {
    title: 'Pandal setup (2 h old, by TestMember)', createdBy: 'member', creatorName: NAME.member, createdAt: ago(2 * HOUR),
    items: todoItems('member', 2 * HOUR, ['Chairs', 'Lights', 'Speakers', 'Carpet']),
  });
  set('festivals/ganesh/todos/t2', {
    title: 'Old checklist (v3.8 array format)', createdBy: 'member2', creatorName: NAME.member2, createdAt: ago(20 * DAY),
    items: [
      { text: 'Order idol', isDone: true, createdBy: 'member2', creatorName: NAME.member2, completedByName: NAME.member },
      { text: 'Book priest', isDone: false, createdBy: 'member2', creatorName: NAME.member2, completedByName: '' },
      { text: 'Prasad list', isDone: false, createdBy: 'member2', creatorName: NAME.member2, completedByName: '' },
    ],
  });

  // 2. Holi Test: manually locked with ₹500 unsettled (cash balance 500).
  festival('holi', 'Holi Test (locked)', Y, {
    created: 55 * DAY, activity: 10 * DAY, isLocked: true, lockedAt: ago(9 * DAY), lockedBy: NAME.admin,
  });
  fund('holi', 'c1', 2000, 'Society management', 'admin', 15 * DAY);
  bill('holi', 'r1', 'Colours', 1500, 'member', 14 * DAY);
  log('festivals/holi', 'f1', 'locked', 'admin', 9 * DAY);

  // 3. Navratri Test: auto-locked (no activity for 40 days), fully settled.
  festival('navratri', 'Navratri Test (idle 40 days)', Y, { created: 50 * DAY, activity: 40 * DAY });
  fund('navratri', 'c1', 1000, 'Society management', 'admin', 45 * DAY);
  bill('navratri', 'r1', 'Dandiya sticks', 1000, 'member', 44 * DAY);
  set('festivals/navratri/notes/n1', {
    title: 'Old note', content: '', createdBy: 'member', creatorName: NAME.member, createdAt: ago(44 * DAY), updatedAt: ago(44 * DAY),
  });

  // 4. Diwali Test: a pre-T10 festival with no lastActivityAt, created 45 days
  //    ago: auto-locked from createdAt until the backfill gives it a time.
  festival('diwali', 'Diwali Test (no lastActivityAt)', Y, { created: 45 * DAY });
  bill('diwali', 'r1', 'Lamps', 600, 'member', 10 * DAY);

  // 5. Kojagiri Test: was auto-locked, the Admin unlocked it yesterday: open.
  festival('kojagiri', 'Kojagiri Test (unlocked yesterday)', Y, {
    created: 48 * DAY, activity: 40 * DAY, isLocked: false, unlockedAt: ago(DAY),
  });
  fund('kojagiri', 'c1', 1500, 'Society management', 'admin', 41 * DAY);
  log('festivals/kojagiri', 'f1', 'unlocked', 'admin', DAY, { reason: 'Late milk bill to add' });

  // 6. Trash Walkthrough Test: fresh, for the T09 steps (R1-R3, C1-C2).
  festival('trashwalk', 'Trash Walkthrough Test', Y, { created: 1 * DAY, activity: 1 * HOUR });
  bill('trashwalk', 'r1', 'R1', 100, 'admin', 2 * HOUR);
  bill('trashwalk', 'r2', 'R2', 200, 'admin', 2 * HOUR);
  bill('trashwalk', 'r3', 'R3', 300, 'admin', 2 * HOUR);
  fund('trashwalk', 'c1', 1000, 'C1', 'admin', 2 * HOUR);
  fund('trashwalk', 'c2', 500, 'C2', 'admin', 2 * HOUR);
  set('festivals/trashwalk/notes/n1', {
    title: 'Note inside (gone after Delete forever)', content: '', createdBy: 'admin', creatorName: NAME.admin,
    createdAt: ago(2 * HOUR), updatedAt: ago(2 * HOUR),
  });

  // 7. Deleted Festival Test: in Trash 10 days, with 2 receipts + 1 collection
  //    deleted WITH it, and 1 receipt deleted on its own before that.
  festival('deletedfest', 'Deleted Festival Test', Y, {
    created: 30 * DAY, activity: 12 * DAY, isDeleted: true, deletedAt: ago(10 * DAY), deletedBy: NAME.admin,
  });
  bill('deletedfest', 'r1', 'Tent (deleted with festival)', 900, 'admin', 20 * DAY, { deleted: 10 * DAY, reason: 'festival' });
  bill('deletedfest', 'r2', 'Food (deleted with festival)', 600, 'member', 20 * DAY, { deleted: 10 * DAY, reason: 'festival' });
  fund('deletedfest', 'c1', 2000, 'Society management', 'admin', 21 * DAY, { deleted: 10 * DAY, reason: 'festival' });
  bill('deletedfest', 'r3', 'Duplicate (deleted on its own)', 150, 'member', 15 * DAY, { deleted: 12 * DAY });

  // 8. Expired Festival Test: in Trash 31 days: the Admin's first sign-in
  //    purges it with everything inside.
  festival('expiredfest', 'Expired Festival Test', Y, {
    created: 60 * DAY, activity: 35 * DAY, isDeleted: true, deletedAt: ago(31 * DAY), deletedBy: NAME.admin,
  });
  bill('expiredfest', 'r1', 'Old receipt', 400, 'admin', 40 * DAY, { deleted: 31 * DAY, reason: 'festival' });
  set('festivals/expiredfest/notes/n1', {
    title: 'Old note', content: '', createdBy: 'admin', creatorName: NAME.admin, createdAt: ago(40 * DAY), updatedAt: ago(40 * DAY),
  });

  // =========================================================================
  // LAST YEAR (for the year picker, clone and the in-festival year switcher)
  // =========================================================================
  // Same name, different capitalisation: Ganesh Test's year switcher lists it.
  festival('ganesh_prev', 'GANESH test', Y - 1, { created: 400 * DAY, activity: 380 * DAY, iconName: 'temple_hindu' });
  fund('ganesh_prev', 'c1', 8000, 'Society management', 'admin', 390 * DAY, { year: Y - 1 });
  bill('ganesh_prev', 'r1', 'Decorations', 5000, 'admin', 385 * DAY, { year: Y - 1 });
  festival('holi_prev', 'Holi Test', Y - 1, { created: 395 * DAY, activity: 370 * DAY, iconName: 'palette' });
  // Pre-v3.9 festival with the old startDate/endDate fields (D17: still loads).
  festival('olddates_prev', 'Old Dates Test', Y - 1, {
    created: 390 * DAY, startDate: ago(390 * DAY), endDate: ago(383 * DAY), iconName: 'celebration',
  });

  // =========================================================================
  // GLOBAL
  // =========================================================================
  set('vendors/v1', { name: 'Decor Vendor Test (2 h old, by TestMember)', phone: '9000000001', notes: '', createdBy: 'member', creatorName: NAME.member, createdAt: ago(2 * HOUR) });
  set('vendors/v2', { name: 'Sound Vendor Test (by TestMember2)', phone: '9000000002', notes: '', createdBy: 'member2', creatorName: NAME.member2, createdAt: ago(5 * DAY) });
  set('member_contacts/m1', {
    id: 'm1', name: 'Secretary Test', phone: '9000000003', designation: 'Secretary', createdBy: 'admin', createdAt: ago(30 * DAY),
    linkedUid: 'member', linkedUsername: NAME.member, linkedEmail: 'member@test.local',
  });

  await flush();

  console.log(`Emulators reset and seeded (project ${PROJECT_ID}, year ${Y} and ${Y - 1}).`);
  console.log(`Accounts: ${ACCOUNTS.map((a) => `${a.email} (${a.role})`).join(', ')}. Password: ${PASSWORD}`);
  console.log('Note: the Admin\'s first sign-in runs the daily Trash purge (look at the Emulator UI first if you want the "before").');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
