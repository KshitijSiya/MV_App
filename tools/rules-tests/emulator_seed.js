'use strict';

// Fills the LOCAL Auth + Firestore emulators with test accounts and a little
// data, for clicking through the app with the new rules (T12).
// Refuses to run unless both emulator hosts are set, so it can never touch
// the live project.
//
// Usage: see README.md ("Click-through on the emulator").
//
// Test accounts (emulator only, password for all: test1234):
//   admin@test.local   Admin
//   member@test.local  Member
//   member2@test.local Member
//   viewer@test.local  Viewer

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

async function main() {
  if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
    console.error('Set FIRESTORE_EMULATOR_HOST and FIREBASE_AUTH_EMULATOR_HOST (the emulators) first. Refusing to run.');
    process.exit(1);
  }
  admin.initializeApp({ projectId: PROJECT_ID });
  const db = admin.firestore();
  const auth = admin.auth();
  const now = Date.now();
  const ago = (ms) => Timestamp.fromMillis(now - ms);
  const year = new Date().getFullYear();

  for (const a of ACCOUNTS) {
    try {
      await auth.deleteUser(a.uid);
    } catch (_) {}
    await auth.createUser({ uid: a.uid, email: a.email, password: PASSWORD, emailVerified: true });
    await db.doc(`users/${a.uid}`).set({
      uid: a.uid, email: a.email, username: a.username, role: a.role,
      createdAt: FieldValue.serverTimestamp(), preferences: { darkMode: false },
    });
    await db.doc(`usernames/${a.username.toLowerCase()}`).set({ uid: a.uid, username: a.username, createdAt: FieldValue.serverTimestamp() });
  }

  await db.doc('app_config/settings').set({
    latest_version: '3.8.0', min_required_version: '1.0.0', update_message: '', update_url: 'https://example.com/app.apk',
  });

  const festival = (id, extra) => db.doc(`festivals/${id}`).set({
    id, name: id === 'demoOpen' ? 'Demo Ganesh' : 'Demo Holi (locked)', nameLower: id === 'demoOpen' ? 'demo ganesh' : 'demo holi (locked)',
    year, type: 'simple', iconName: 'event', isPinned: false, isDeleted: false, createdBy: 'admin',
    createdAt: ago(2 * 86400e3), lastActivityAt: ago(3600e3), ...extra,
  });
  await festival('demoOpen', {});
  await festival('demoLocked', { isLocked: true, lockedAt: ago(3600e3), lockedBy: 'TestAdmin' });

  for (const fid of ['demoOpen', 'demoLocked']) {
    await db.doc(`festivals/${fid}/bills/b1`).set({
      id: 'b1', festivalId: fid, title: 'Flowers', totalAmount: 500, receiptDate: ago(86400e3), description: '',
      createdBy: 'member', receiptUrl: null, storagePath: null, imageUrl: null, isDeleted: false, year,
      createdAt: ago(86400e3), updatedAt: ago(86400e3), lastEditedBy: null, paidBy: 'TestMember',
      isReimbursement: true, deletedBy: null, deletedAt: null,
    });
    await db.doc(`festivals/${fid}/funds/c1`).set({
      id: 'c1', festivalId: fid, amount: 2000, dateReceived: ago(86400e3), year, createdBy: 'admin', isDeleted: false,
      createdAt: ago(86400e3), updatedAt: ago(86400e3), lastEditedBy: null, receivedFrom: 'Society', handledBy: 'TestAdmin',
    });
    await db.doc(`festivals/${fid}/todos/t1`).set({
      title: 'Setup', createdBy: 'member', creatorName: 'TestMember', createdAt: ago(86400e3),
      items: {
        a: { text: 'Chairs', isDone: false, createdBy: 'member', creatorName: 'TestMember', completedByName: '', createdAt: ago(86400e3), order: 0 },
        b: { text: 'Lights', isDone: false, createdBy: 'member', creatorName: 'TestMember', completedByName: '', createdAt: ago(86400e3), order: 1 },
      },
    });
    await db.doc(`festivals/${fid}/notes/n1`).set({
      title: 'Budget', content: 'Ask for 5000', createdBy: 'member', creatorName: 'TestMember',
      createdAt: ago(86400e3), updatedAt: ago(86400e3),
    });
  }
  await db.doc('vendors/v1').set({ name: 'Decor Co', phone: '', notes: '', createdBy: 'member', creatorName: 'TestMember', createdAt: ago(86400e3) });

  console.log(`Seeded the emulators (project ${PROJECT_ID}). Accounts: ${ACCOUNTS.map((a) => a.email).join(', ')}; password ${PASSWORD}.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
