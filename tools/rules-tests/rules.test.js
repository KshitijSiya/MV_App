'use strict';

// Tests for firestore.rules (T12) against the local Firestore emulator.
// Run with `npm test` in this folder (see README.md).
//
// Users (made-up ids, no real data):
//   admin  (Admin)   mem (Member)   mem2 (another Member)   viewer (Viewer)
//   anon = signed out
//
// The writes below copy what the app sends (services in lib/), so a passing
// test means the real save is allowed, and a failing one that it's refused.

const fs = require('fs');
const path = require('path');
const { test, describe, before, after, beforeEach } = require('node:test');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  collection,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  deleteField,
  writeBatch,
  runTransaction,
  serverTimestamp,
  Timestamp,
  query,
  where,
  collectionGroup,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-mv-rules';
const MIN = 60 * 1000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;

let env;

const ago = (ms) => Timestamp.fromMillis(Date.now() - ms);

function db(uid) {
  return uid ? env.authenticatedContext(uid).firestore() : env.unauthenticatedContext().firestore();
}

// ---------------------------------------------------------------------------
// Seed data: fresh before every test
// ---------------------------------------------------------------------------

const FESTIVALS = {
  // Active, open.
  fOpen: { createdAt: ago(10 * DAY), lastActivityAt: ago(1 * HOUR) },
  // Locked by the Admin.
  fLocked: { createdAt: ago(10 * DAY), lastActivityAt: ago(1 * HOUR), isLocked: true },
  // No activity for 40 days: auto-locked.
  fAuto: { createdAt: ago(60 * DAY), lastActivityAt: ago(40 * DAY) },
  // Old festival without lastActivityAt: counts from createdAt (auto-locked).
  fOld: { createdAt: ago(40 * DAY) },
  // Auto-locked, then unlocked yesterday: open again.
  fUnlocked: { createdAt: ago(60 * DAY), lastActivityAt: ago(40 * DAY), unlockedAt: ago(1 * DAY), isLocked: false },
  // In Trash (and idle long enough to be auto-locked too).
  fDel: { createdAt: ago(60 * DAY), lastActivityAt: ago(40 * DAY), isDeleted: true, deletedAt: ago(5 * DAY), deletedBy: 'admin' },
};

function festivalData(id, extra) {
  return {
    id,
    name: id,
    nameLower: id.toLowerCase(),
    year: 2026,
    type: 'simple',
    iconName: 'event',
    isPinned: false,
    isDeleted: false,
    createdBy: 'admin',
    ...extra,
  };
}

function billData(fid, id, extra = {}) {
  return {
    id,
    festivalId: fid,
    title: 'Flowers',
    totalAmount: 500,
    receiptDate: ago(1 * DAY),
    description: '',
    createdBy: 'mem',
    receiptUrl: 'https://example.com/r.jpg',
    storagePath: null,
    imageUrl: null,
    isDeleted: false,
    year: 2026,
    createdAt: ago(4 * MIN),
    updatedAt: ago(4 * MIN),
    lastEditedBy: null,
    paidBy: '',
    isReimbursement: false,
    deletedBy: null,
    deletedAt: null,
    ...extra,
  };
}

function fundData(fid, id, extra = {}) {
  return {
    id,
    festivalId: fid,
    amount: 1000,
    dateReceived: ago(1 * DAY),
    year: 2026,
    createdBy: 'mem',
    isDeleted: false,
    createdAt: ago(4 * MIN),
    updatedAt: ago(4 * MIN),
    lastEditedBy: null,
    receivedFrom: 'Society',
    handledBy: 'mem',
    ...extra,
  };
}

async function seed() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    const b = writeBatch(d);
    const user = (uid, role) =>
      b.set(doc(d, 'users', uid), {
        uid,
        email: `${uid}@example.com`,
        username: uid,
        role,
        createdAt: ago(100 * DAY),
        preferences: { darkMode: false },
      });
    user('admin', 'Admin');
    user('mem', 'Member');
    user('mem2', 'Member');
    user('viewer', 'Viewer');
    b.set(doc(d, 'usernames', 'mem'), { uid: 'mem', username: 'mem', createdAt: ago(100 * DAY) });
    b.set(doc(d, 'app_config', 'settings'), {
      latest_version: '3.8.0',
      min_required_version: '3.8.0',
      update_url: 'https://example.com/app.apk',
    });

    for (const [id, extra] of Object.entries(FESTIVALS)) {
      b.set(doc(d, 'festivals', id), festivalData(id, extra));
    }

    const bill = (fid, id, extra) => b.set(doc(d, 'festivals', fid, 'bills', id), billData(fid, id, extra));
    bill('fOpen', 'mem4', {}); // Member's own, 4 minutes old
    bill('fOpen', 'mem6', { createdAt: ago(6 * MIN) }); // Member's own, 6 minutes old
    bill('fOpen', 'reimb', { createdAt: ago(1 * DAY), isReimbursement: true }); // "To Be Paid"
    bill('fOpen', 'trashed', { isDeleted: true, deletedAt: ago(1 * DAY), deletedBy: 'mem', deleteReason: 'individual' });
    bill('fOpen', 'trashedOld', { createdAt: ago(1 * DAY), isDeleted: true }); // old delete: no deletedAt/deleteReason
    bill('fLocked', 'lockedBill', { createdAt: ago(1 * MIN), isReimbursement: true });
    bill('fLocked', 'lockedTrashed', { createdAt: ago(1 * DAY), isDeleted: true }); // in a locked festival, missing reason
    bill('fDel', 'withFestival', { isDeleted: true, deletedAt: ago(5 * DAY), deletedBy: 'admin', deleteReason: 'festival' });
    b.set(doc(d, 'festivals', 'fOpen', 'bills', 'mem4', 'logs', 'l1'), {
      action: 'created', changedBy: 'mem', changedByUsername: 'mem', timestamp: ago(4 * MIN),
    });

    const fund = (fid, id, extra) => b.set(doc(d, 'festivals', fid, 'funds', id), fundData(fid, id, extra));
    fund('fOpen', 'fund4', {});
    fund('fOpen', 'fund6', { createdAt: ago(6 * MIN) });
    fund('fOpen', 'fundTrashed', { isDeleted: true, deletedAt: ago(1 * DAY), deletedBy: 'mem', deleteReason: 'individual' });

    const hubItem = (fid, sub, id, extra) =>
      b.set(doc(d, 'festivals', fid, sub, id), { createdBy: 'mem', creatorName: 'mem', createdAt: ago(30 * MIN), ...extra });
    hubItem('fOpen', 'notes', 'note30', { title: 'T', content: 'C', updatedAt: ago(30 * MIN) });
    hubItem('fOpen', 'notes', 'note2h', { title: 'T', content: 'C', createdAt: ago(2 * HOUR) });
    hubItem('fLocked', 'notes', 'lockedNote', { title: 'T', content: 'C', createdAt: ago(1 * MIN) });
    const items = {
      a: { text: 'Chairs', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '', createdAt: ago(30 * MIN), order: 0 },
      b: { text: 'Lights', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '', createdAt: ago(30 * MIN), order: 1 },
    };
    hubItem('fOpen', 'todos', 'todo30', { title: 'Setup', items });
    hubItem('fOpen', 'todos', 'todo2h', { title: 'Old', items, createdAt: ago(2 * HOUR) });
    hubItem('fOpen', 'todos', 'todoArray', {
      title: 'v3.8 group',
      createdAt: ago(2 * HOUR),
      items: [
        { text: 'Chairs', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '' },
        { text: 'Lights', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '' },
      ],
    });
    hubItem('fLocked', 'todos', 'lockedTodo', { title: 'L', items, createdAt: ago(1 * MIN) });
    hubItem('fOpen', 'memories', 'slot1', { imageUrl: 'https://example.com/m.jpg', caption: '' });
    hubItem('fLocked', 'memories', 'slot1', { imageUrl: 'https://example.com/m.jpg', caption: '', createdAt: ago(1 * MIN) });
    hubItem('fDel', 'notes', 'delNote', { title: 'T', content: 'C' });

    b.set(doc(d, 'vendors', 'v30'), { name: 'Decor', phone: '', notes: '', createdBy: 'mem', creatorName: 'mem', createdAt: ago(30 * MIN) });
    b.set(doc(d, 'vendors', 'v2h'), { name: 'Sound', phone: '', notes: '', createdBy: 'mem', creatorName: 'mem', createdAt: ago(2 * HOUR) });
    b.set(doc(d, 'member_contacts', 'c1'), { id: 'c1', name: 'Secretary', phone: '', designation: 'Member', createdBy: 'admin', createdAt: ago(DAY) });
    await b.commit();
  });
}

// ---------------------------------------------------------------------------
// App-shaped writes (mirror lib/ services)
// ---------------------------------------------------------------------------

const fest = (d, fid) => doc(d, 'festivals', fid);

// runFestivalWrite: read the festival, do the change, set lastActivityAt.
function festivalWrite(d, fid, build) {
  return runTransaction(d, async (tx) => {
    await tx.get(fest(d, fid));
    await build(tx);
    tx.update(fest(d, fid), { lastActivityAt: serverTimestamp() });
  });
}

function log(tx, parentRef, uid, action) {
  tx.set(doc(collection(parentRef, 'logs')), {
    action,
    changedBy: uid,
    changedByUsername: uid,
    timestamp: serverTimestamp(),
  });
}

function newBill(uid, fid, id, overrides = {}) {
  return {
    ...billData(fid, id, { createdBy: uid }),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function addBill(uid, fid, overrides = {}) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(collection(d, 'festivals', fid, 'bills'));
    tx.set(ref, newBill(uid, fid, ref.id, overrides));
    log(tx, ref, uid, 'created');
  });
}

function addFund(uid, fid, overrides = {}) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(collection(d, 'festivals', fid, 'funds'));
    tx.set(ref, {
      ...fundData(fid, ref.id, { createdBy: uid }),
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
      ...overrides,
    });
    log(tx, ref, uid, 'created');
  });
}

function editBill(uid, fid, billId, fields = {}) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(d, 'festivals', fid, 'bills', billId);
    tx.update(ref, {
      title: 'Edited',
      totalAmount: 600,
      receiptDate: ago(DAY),
      description: 'x',
      receiptUrl: 'https://example.com/r.jpg',
      storagePath: null,
      paidBy: '',
      isReimbursement: false,
      updatedAt: serverTimestamp(),
      lastEditedBy: uid,
      ...fields,
    });
    log(tx, ref, uid, 'edited');
  });
}

function softDelete(uid, fid, kind, id) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(d, 'festivals', fid, kind, id);
    tx.update(ref, { isDeleted: true, deletedAt: serverTimestamp(), deletedBy: uid, deleteReason: 'individual' });
    log(tx, ref, uid, 'deleted');
  });
}

function restoreItem(uid, fid, kind, id) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(d, 'festivals', fid, kind, id);
    await tx.get(ref);
    tx.update(ref, {
      isDeleted: false, deletedAt: null, deletedBy: null, deleteReason: null,
      updatedAt: serverTimestamp(), lastEditedBy: uid,
    });
    log(tx, ref, uid, 'restored');
  });
}

function settle(uid, fid, billId, extra = {}) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(d, 'festivals', fid, 'bills', billId);
    tx.update(ref, { isReimbursement: false, updatedAt: serverTimestamp(), lastEditedBy: uid, ...extra });
    log(tx, ref, uid, 'reimbursement_settled');
  });
}

function hubCreate(uid, fid, sub, data, id) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = id ? doc(d, 'festivals', fid, sub, id) : doc(collection(d, 'festivals', fid, sub));
    tx.set(ref, { createdBy: uid, creatorName: uid, createdAt: serverTimestamp(), ...data });
  });
}

function hubUpdate(uid, fid, sub, id, data) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => {
    const ref = doc(d, 'festivals', fid, sub, id);
    await tx.get(ref);
    tx.update(ref, data);
  });
}

function hubDelete(uid, fid, sub, id) {
  const d = db(uid);
  return festivalWrite(d, fid, async (tx) => tx.delete(doc(d, 'festivals', fid, sub, id)));
}

// UserService.acceptAdminTransfer
function acceptTransfer(uid, { promote = true, demote = true, removeOffer = true, oldAdmin = 'admin' } = {}) {
  const d = db(uid);
  return runTransaction(d, async (tx) => {
    await tx.get(doc(d, 'app_config', 'admin_transfer'));
    if (promote) tx.update(doc(d, 'users', uid), { role: 'Admin' });
    if (demote) tx.update(doc(d, 'users', oldAdmin), { role: 'Member' });
    if (removeOffer) tx.delete(doc(d, 'app_config', 'admin_transfer'));
  });
}

async function offerTransfer(to = 'mem') {
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), 'app_config', 'admin_transfer'), {
      fromUid: 'admin', fromUsername: 'admin', toUid: to, toUsername: to, timestamp: ago(MIN),
    }));
}

// ---------------------------------------------------------------------------

before(async () => {
  const host = process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';
  const [h, p] = host.split(':');
  env = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      host: h,
      port: Number(p),
      rules: fs.readFileSync(path.join(__dirname, '..', '..', 'firestore.rules'), 'utf8'),
    },
  });
});

after(async () => {
  if (env) await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed();
});

// ===========================================================================

describe('reads', () => {
  test('signed-out: only app_config and usernames', async () => {
    await assertSucceeds(getDoc(doc(db(), 'app_config', 'settings')));
    await assertSucceeds(getDoc(doc(db(), 'usernames', 'mem')));
    await assertFails(getDoc(doc(db(), 'users', 'mem')));
    await assertFails(getDoc(doc(db(), 'festivals', 'fOpen')));
    await assertFails(getDoc(doc(db(), 'festivals', 'fOpen', 'bills', 'mem4')));
    await assertFails(getDoc(doc(db(), 'vendors', 'v30')));
  });

  test('a Viewer can read everything the app shows', async () => {
    const d = db('viewer');
    await assertSucceeds(getDoc(doc(d, 'users', 'mem')));
    await assertSucceeds(getDocs(collection(d, 'users')));
    await assertSucceeds(getDoc(doc(d, 'festivals', 'fOpen')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'bills')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'bills', 'mem4', 'logs')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'funds')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'logs')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'notes')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'todos')));
    await assertSucceeds(getDocs(collection(d, 'festivals', 'fOpen', 'memories')));
    await assertSucceeds(getDocs(collection(d, 'vendors')));
    await assertSucceeds(getDocs(collection(d, 'member_contacts')));
  });

  test('collection-group dashboard and Trash queries are allowed', async () => {
    const d = db('viewer');
    for (const g of ['bills', 'funds']) {
      await assertSucceeds(getDocs(query(collectionGroup(d, g), where('year', '==', 2026), where('isDeleted', '==', false))));
      await assertSucceeds(getDocs(query(collectionGroup(d, g), where('isDeleted', '==', true))));
      await assertFails(getDocs(query(collectionGroup(db(), g), where('year', '==', 2026))));
    }
  });

  test('unknown collections are denied', async () => {
    await assertFails(getDoc(doc(db('admin'), 'bill_categories', 'x')));
    await assertFails(setDoc(doc(db('admin'), 'bill_categories', 'x'), { a: 1 }));
    await assertFails(setDoc(doc(db('admin'), 'festivals', 'fOpen', 'schedule', 'x'), { a: 1 }));
  });
});

describe('sign-up and users', () => {
  // AuthService.signUpWithEmailAndPassword: one transaction.
  function signUp(uid, name, role = 'Viewer') {
    const d = db(uid);
    return runTransaction(d, async (tx) => {
      const nameRef = doc(d, 'usernames', name.toLowerCase());
      await tx.get(nameRef);
      tx.set(doc(d, 'users', uid), {
        uid, email: `${uid}@example.com`, username: name, role,
        createdAt: serverTimestamp(), preferences: { darkMode: false },
      });
      tx.set(nameRef, { uid, username: name, createdAt: serverTimestamp() });
    });
  }

  test('sign-up creates a Viewer and claims the username', async () => {
    await assertSucceeds(signUp('newbie', 'Newbie'));
  });

  test('sign-up as Admin or Member is refused', async () => {
    await assertFails(signUp('newbie', 'Newbie', 'Admin'));
    await assertFails(signUp('newbie', 'Newbie', 'Member'));
  });

  test("can't create someone else's user doc", async () => {
    await assertFails(setDoc(doc(db('newbie'), 'users', 'other'), { uid: 'other', role: 'Viewer' }));
  });

  test("sign-up with a taken username is refused (can't overwrite the registry)", async () => {
    await assertFails(signUp('newbie', 'mem'));
  });

  test('users update their own profile, never their role', async () => {
    await assertSucceeds(updateDoc(doc(db('mem'), 'users', 'mem'), { 'preferences.darkMode': true }));
    await assertFails(updateDoc(doc(db('mem'), 'users', 'mem'), { role: 'Admin' }));
    await assertFails(updateDoc(doc(db('viewer'), 'users', 'viewer'), { role: 'Admin' }));
    await assertFails(updateDoc(doc(db('viewer'), 'users', 'viewer'), { role: 'Member' }));
    await assertFails(updateDoc(doc(db('mem'), 'users', 'mem'), { email: 'x@example.com' }));
    await assertFails(updateDoc(doc(db('mem'), 'users', 'mem2'), { 'preferences.darkMode': true }));
  });

  test('Admin changes Viewer <-> Member on others only', async () => {
    // UserService.updateUserRole: a transaction that reads the user first.
    const setRole = (by, uid, role) => {
      const d = db(by);
      return runTransaction(d, async (tx) => {
        await tx.get(doc(d, 'users', uid));
        tx.update(doc(d, 'users', uid), { role });
      });
    };
    await assertSucceeds(setRole('admin', 'viewer', 'Member'));
    await assertSucceeds(setRole('admin', 'mem2', 'Viewer'));
    await assertFails(setRole('admin', 'mem', 'Admin'));
    await assertFails(setRole('admin', 'admin', 'Member'));
    await assertFails(setRole('mem', 'viewer', 'Member'));
    await assertFails(updateDoc(doc(db('admin'), 'users', 'mem'), { username: 'renamed' }));
  });

  test('user docs are never deleted', async () => {
    await assertFails(deleteDoc(doc(db('admin'), 'users', 'mem')));
    await assertFails(deleteDoc(doc(db('mem'), 'users', 'mem')));
  });
});

describe('usernames registry', () => {
  test('create own, never overwrite, delete own', async () => {
    await assertSucceeds(setDoc(doc(db('mem2'), 'usernames', 'newname'), { uid: 'mem2', username: 'newname' }));
    await assertFails(setDoc(doc(db('mem2'), 'usernames', 'other'), { uid: 'mem', username: 'other' }));
    await assertFails(setDoc(doc(db('mem2'), 'usernames', 'mem'), { uid: 'mem2', username: 'mem' }));
    await assertFails(setDoc(doc(db('mem'), 'usernames', 'mem'), { uid: 'mem', username: 'MEM' }));
    await assertFails(deleteDoc(doc(db('mem2'), 'usernames', 'mem')));
    await assertSucceeds(deleteDoc(doc(db('mem'), 'usernames', 'mem')));
  });

  test('Admin can delete any username; signed-out cannot create', async () => {
    await assertSucceeds(deleteDoc(doc(db('admin'), 'usernames', 'mem')));
    await assertFails(setDoc(doc(db(), 'usernames', 'x'), { uid: 'x' }));
  });
});

describe('app_config', () => {
  test('settings (update_url) and maintenance are Admin only', async () => {
    for (const uid of ['mem', 'viewer']) {
      await assertFails(updateDoc(doc(db(uid), 'app_config', 'settings'), { update_url: 'https://evil.example.com' }));
      await assertFails(setDoc(doc(db(uid), 'app_config', 'maintenance'), { lastPurgeAt: serverTimestamp() }));
    }
    await assertFails(updateDoc(doc(db(), 'app_config', 'settings'), { update_url: 'https://evil.example.com' }));
    await assertSucceeds(updateDoc(doc(db('admin'), 'app_config', 'settings'), { latest_version: '3.9.0' }));
    await assertSucceeds(setDoc(doc(db('admin'), 'app_config', 'maintenance'), { lastPurgeAt: serverTimestamp() }));
  });

  test('other app_config docs are denied', async () => {
    await assertFails(setDoc(doc(db('admin'), 'app_config', 'other'), { a: 1 }));
  });
});

describe('admin transfer', () => {
  test('only the Admin offers, as themself', async () => {
    const offer = (by, from, to) => setDoc(doc(db(by), 'app_config', 'admin_transfer'), {
      fromUid: from, fromUsername: from, toUid: to, toUsername: to, timestamp: serverTimestamp(),
    });
    await assertFails(offer('mem', 'mem', 'mem2'));
    await assertFails(offer('mem', 'admin', 'mem'));
    await assertFails(offer('admin', 'mem2', 'mem'));
    await assertFails(offer('admin', 'admin', 'admin'));
    await assertSucceeds(offer('admin', 'admin', 'mem'));
    await assertSucceeds(offer('admin', 'admin', 'mem2')); // a new offer replaces the pending one
  });

  test('the named Member accepts with the full batch', async () => {
    await offerTransfer('mem');
    await assertSucceeds(acceptTransfer('mem'));
    let after;
    await env.withSecurityRulesDisabled(async (ctx) => {
      after = {
        admin: (await getDoc(doc(ctx.firestore(), 'users', 'admin'))).data().role,
        mem: (await getDoc(doc(ctx.firestore(), 'users', 'mem'))).data().role,
        offer: (await getDoc(doc(ctx.firestore(), 'app_config', 'admin_transfer'))).exists(),
      };
    });
    if (after.admin !== 'Member' || after.mem !== 'Admin' || after.offer) throw new Error(JSON.stringify(after));
  });

  test('someone not named cannot accept', async () => {
    await offerTransfer('mem');
    await assertFails(acceptTransfer('mem2'));
    await assertFails(acceptTransfer('viewer'));
  });

  test('a partial batch is refused', async () => {
    await offerTransfer('mem');
    await assertFails(acceptTransfer('mem', { demote: false }));
    await assertFails(acceptTransfer('mem', { removeOffer: false }));
    await assertFails(acceptTransfer('mem', { promote: false }));
    await assertFails(acceptTransfer('mem', { oldAdmin: 'mem2' }));
  });

  test('no offer, no accept', async () => {
    await assertFails(acceptTransfer('mem', { removeOffer: false }));
  });

  test('decline (recipient) and cancel (Admin); nobody else', async () => {
    await offerTransfer('mem');
    await assertFails(deleteDoc(doc(db('mem2'), 'app_config', 'admin_transfer')));
    await assertSucceeds(deleteDoc(doc(db('mem'), 'app_config', 'admin_transfer')));
    await offerTransfer('mem');
    await assertSucceeds(deleteDoc(doc(db('admin'), 'app_config', 'admin_transfer')));
  });
});

describe('festivals', () => {
  // FinanceService.addFestival (toCreateMap)
  const create = (uid, extra = {}) => {
    const d = db(uid);
    const ref = doc(collection(d, 'festivals'));
    return setDoc(ref, {
      ...festivalData(ref.id, {}),
      createdBy: uid,
      createdAt: serverTimestamp(),
      lastActivityAt: serverTimestamp(),
      ...extra,
    });
  };

  test('only the Admin creates (and clones) festivals', async () => {
    await assertSucceeds(create('admin'));
    await assertFails(create('mem'));
    await assertFails(create('viewer'));
    await assertFails(create('admin', { createdAt: ago(0) }));
    // Clone: several in one transaction.
    const d = db('admin');
    await assertSucceeds(runTransaction(d, async (tx) => {
      for (let i = 0; i < 3; i++) {
        const ref = doc(collection(d, 'festivals'));
        tx.set(ref, { ...festivalData(ref.id, {}), createdAt: serverTimestamp(), lastActivityAt: serverTimestamp() });
      }
    }));
  });

  test('rename and pin work while locked; Admin only', async () => {
    for (const fid of ['fLocked', 'fAuto', 'fOpen']) {
      await assertSucceeds(updateDoc(fest(db('admin'), fid), { name: 'New', nameLower: 'new', iconName: 'star' }));
      await assertSucceeds(updateDoc(fest(db('admin'), fid), { isPinned: true }));
    }
    await assertFails(updateDoc(fest(db('mem'), 'fOpen'), { name: 'New', nameLower: 'new' }));
    await assertFails(updateDoc(fest(db('mem'), 'fOpen'), { isPinned: true }));
  });

  // FinanceService.lockFestival / unlockFestival
  const lock = (uid, fid) => {
    const d = db(uid);
    return runTransaction(d, async (tx) => {
      await tx.get(fest(d, fid));
      tx.update(fest(d, fid), { isLocked: true, lockedAt: serverTimestamp(), lockedBy: uid });
      log(tx, fest(d, fid), uid, 'locked');
    });
  };
  const unlock = (uid, fid) => {
    const d = db(uid);
    return runTransaction(d, async (tx) => {
      await tx.get(fest(d, fid));
      tx.update(fest(d, fid), { isLocked: false, unlockedAt: serverTimestamp() });
      tx.set(doc(collection(fest(d, fid), 'logs')), {
        action: 'unlocked', changedBy: uid, changedByUsername: uid, reason: 'Late receipt', timestamp: serverTimestamp(),
      });
    });
  };

  test('lock and unlock: Admin only, with the log', async () => {
    await assertFails(lock('mem', 'fOpen'));
    await assertSucceeds(lock('admin', 'fOpen'));
    await assertFails(unlock('mem', 'fLocked'));
    await assertSucceeds(unlock('admin', 'fLocked'));
    await assertSucceeds(unlock('admin', 'fAuto'));
    await assertSucceeds(unlock('admin', 'fOld'));
  });

  test('after unlock, the festival takes writes again', async () => {
    await assertFails(addBill('mem', 'fAuto'));
    await assertSucceeds(unlock('admin', 'fAuto'));
    await assertSucceeds(addBill('mem', 'fAuto'));
  });

  test('lock fields change only through lock/unlock', async () => {
    await assertFails(updateDoc(fest(db('admin'), 'fOpen'), { isLocked: true, name: 'x' }));
    await assertFails(updateDoc(fest(db('admin'), 'fOpen'), { unlockedAt: ago(0) }));
    await assertFails(updateDoc(fest(db('admin'), 'fOpen'), { isLocked: true, lockedAt: ago(DAY) }));
  });

  test('other changes are refused while locked, even for the Admin', async () => {
    for (const fid of ['fLocked', 'fAuto', 'fOld']) {
      await assertFails(updateDoc(fest(db('admin'), fid), { type: 'advanced' }));
      await assertFails(updateDoc(fest(db('admin'), fid), { isDeleted: true, deletedAt: serverTimestamp(), deletedBy: 'admin' }));
      await assertFails(updateDoc(fest(db('admin'), fid), { lastActivityAt: serverTimestamp() }));
    }
    await assertSucceeds(updateDoc(fest(db('admin'), 'fUnlocked'), { type: 'advanced' }));
  });

  test('Members may only touch lastActivityAt (server time), while open', async () => {
    await assertSucceeds(updateDoc(fest(db('mem'), 'fOpen'), { lastActivityAt: serverTimestamp() }));
    await assertFails(updateDoc(fest(db('mem'), 'fOpen'), { lastActivityAt: ago(0) }));
    await assertFails(updateDoc(fest(db('mem'), 'fLocked'), { lastActivityAt: serverTimestamp() }));
    await assertFails(updateDoc(fest(db('mem'), 'fDel'), { lastActivityAt: serverTimestamp() }));
    await assertFails(updateDoc(fest(db('viewer'), 'fOpen'), { lastActivityAt: serverTimestamp() }));
    await assertFails(updateDoc(fest(db('mem'), 'fOpen'), { lastActivityAt: serverTimestamp(), isPinned: true }));
  });

  test('delete festival (to Trash) with its items, in one go: Admin only', async () => {
    // FinanceService.deleteFestival (one chunk; festival doc last).
    const run = (uid) => {
      const d = db(uid);
      return runTransaction(d, async (tx) => {
        for (const [kind, id] of [['bills', 'mem4'], ['bills', 'mem6'], ['bills', 'reimb'], ['funds', 'fund4'], ['funds', 'fund6']]) {
          const ref = doc(d, 'festivals', 'fOpen', kind, id);
          tx.update(ref, { isDeleted: true, deletedAt: serverTimestamp(), deletedBy: uid, deleteReason: 'festival' });
          log(tx, ref, uid, 'deleted');
        }
        tx.update(fest(d, 'fOpen'), { isDeleted: true, deletedAt: serverTimestamp(), deletedBy: uid });
      });
    };
    await assertFails(run('mem'));
    await assertSucceeds(run('admin'));
  });

  test('restore festival from Trash with its items, even if it would be auto-locked', async () => {
    // FinanceService.restoreFestival
    const run = (uid) => {
      const d = db(uid);
      return runTransaction(d, async (tx) => {
        const ref = doc(d, 'festivals', 'fDel', 'bills', 'withFestival');
        tx.update(ref, {
          isDeleted: false, deletedAt: null, deletedBy: null, deleteReason: null,
          updatedAt: serverTimestamp(), lastEditedBy: uid,
        });
        log(tx, ref, uid, 'restored');
        tx.update(fest(d, 'fDel'), { isDeleted: false, deletedAt: null, deletedBy: null, lastActivityAt: serverTimestamp() });
      });
    };
    await assertFails(run('mem'));
    await assertSucceeds(run('admin'));
  });

  test('permanent delete: Admin, from Trash only', async () => {
    await assertFails(deleteDoc(fest(db('admin'), 'fOpen')));
    await assertFails(deleteDoc(fest(db('mem'), 'fDel')));
    await assertSucceeds(deleteDoc(fest(db('admin'), 'fDel')));
  });

  test('festival logs: Admin creates, nobody edits, Admin purges', async () => {
    const entry = (uid) => ({ action: 'locked', changedBy: uid, changedByUsername: uid, timestamp: serverTimestamp() });
    await assertFails(setDoc(doc(db('mem'), 'festivals', 'fOpen', 'logs', 'x'), entry('mem')));
    await assertFails(setDoc(doc(db('admin'), 'festivals', 'fOpen', 'logs', 'x'), entry('mem')));
    await assertSucceeds(setDoc(doc(db('admin'), 'festivals', 'fOpen', 'logs', 'x'), entry('admin')));
    await assertFails(updateDoc(doc(db('admin'), 'festivals', 'fOpen', 'logs', 'x'), { action: 'unlocked' }));
    await assertFails(deleteDoc(doc(db('mem'), 'festivals', 'fOpen', 'logs', 'x')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'festivals', 'fOpen', 'logs', 'x')));
  });
});

describe('receipts (bills)', () => {
  test('Members and the Admin add receipts; Viewers and signed-out cannot', async () => {
    await assertSucceeds(addBill('mem', 'fOpen'));
    await assertSucceeds(addBill('admin', 'fOpen'));
    await assertSucceeds(addBill('mem', 'fUnlocked'));
    await assertFails(addBill('viewer', 'fOpen'));
    await assertFails(festivalWrite(db(), 'fOpen', async (tx) => tx.set(doc(db(), 'festivals', 'fOpen', 'bills', 'x'), newBill('anon', 'fOpen', 'x'))));
  });

  test('receipt fields are checked on create', async () => {
    await assertFails(addBill('mem', 'fOpen', { createdBy: 'mem2' }));
    await assertFails(addBill('mem', 'fOpen', { createdAt: ago(0) }));
    await assertFails(addBill('mem', 'fOpen', { totalAmount: 0 }));
    await assertFails(addBill('mem', 'fOpen', { totalAmount: -5 }));
    await assertFails(addBill('mem', 'fOpen', { totalAmount: 10.5 }));
    await assertFails(addBill('mem', 'fOpen', { totalAmount: '500' }));
    await assertFails(addBill('mem', 'fOpen', { totalAmount: 10000000 }));
    await assertSucceeds(addBill('mem', 'fOpen', { totalAmount: 9999999 }));
    await assertFails(addBill('mem', 'fOpen', { isDeleted: true }));
    await assertFails(addBill('mem', 'fOpen', { festivalId: 'fLocked' }));
  });

  test('Member edits own receipt at 4 min, not at 6 min', async () => {
    await assertSucceeds(editBill('mem', 'fOpen', 'mem4'));
    await assertFails(editBill('mem', 'fOpen', 'mem6'));
  });

  test("Member can't edit or delete another Member's receipt", async () => {
    await assertFails(editBill('mem2', 'fOpen', 'mem4'));
    await assertFails(softDelete('mem2', 'fOpen', 'bills', 'mem4'));
    await assertFails(editBill('viewer', 'fOpen', 'mem4'));
  });

  test('the Admin edits any receipt at any time', async () => {
    await assertSucceeds(editBill('admin', 'fOpen', 'mem6'));
    await assertSucceeds(editBill('admin', 'fOpen', 'reimb'));
  });

  test("createdBy / createdAt can't be changed, even by the Admin", async () => {
    await assertFails(editBill('mem', 'fOpen', 'mem4', { createdBy: 'mem2' }));
    await assertFails(editBill('admin', 'fOpen', 'mem6', { createdAt: ago(0) }));
    await assertFails(editBill('mem', 'fOpen', 'mem4', { createdAt: serverTimestamp() }));
  });

  test('edit amount must stay a valid whole number', async () => {
    await assertFails(editBill('admin', 'fOpen', 'mem6', { totalAmount: 12.5 }));
    await assertFails(editBill('admin', 'fOpen', 'mem6', { totalAmount: 0 }));
  });

  test('Member soft-deletes own receipt within 5 minutes', async () => {
    await assertSucceeds(softDelete('mem', 'fOpen', 'bills', 'mem4'));
    await assertFails(softDelete('mem', 'fOpen', 'bills', 'mem6'));
    await assertSucceeds(softDelete('admin', 'fOpen', 'bills', 'mem6'));
  });

  test('restore from Trash is Admin only', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      updateDoc(doc(ctx.firestore(), 'festivals', 'fOpen', 'bills', 'trashed'), { createdAt: ago(1 * MIN) }));
    await assertFails(restoreItem('mem', 'fOpen', 'bills', 'trashed'));
    await assertSucceeds(restoreItem('admin', 'fOpen', 'bills', 'trashed'));
  });

  test('settle "To Be Paid": creator at any time, or the Admin; only those fields', async () => {
    await assertFails(settle('mem2', 'fOpen', 'reimb'));
    await assertFails(settle('viewer', 'fOpen', 'reimb'));
    await assertFails(settle('mem', 'fOpen', 'reimb', { title: 'changed' }));
    await assertFails(settle('mem', 'fOpen', 'reimb', { lastEditedBy: 'mem2' }));
    await assertSucceeds(settle('mem', 'fOpen', 'reimb'));
  });

  test('the Admin settles any reimbursement', async () => {
    await assertSucceeds(settle('admin', 'fOpen', 'reimb'));
  });

  test('a settled receipt cannot be "settled" again by its creator', async () => {
    await assertFails(settle('mem', 'fOpen', 'mem6'));
  });

  test('permanent delete: Admin, items in Trash only', async () => {
    await assertFails(deleteDoc(doc(db('mem'), 'festivals', 'fOpen', 'bills', 'trashed')));
    await assertFails(deleteDoc(doc(db('admin'), 'festivals', 'fOpen', 'bills', 'mem4')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'festivals', 'fOpen', 'bills', 'trashed')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'festivals', 'fDel', 'bills', 'withFestival')));
  });

  test("the purge job's backfill works on items in Trash, even in locked festivals", async () => {
    // TrashMaintenance._backfillOldDeletes: items of several festivals in one batch.
    const d = db('admin');
    await assertSucceeds(runTransaction(d, async (tx) => {
      tx.update(doc(d, 'festivals', 'fOpen', 'bills', 'trashedOld'), { deletedAt: serverTimestamp(), deleteReason: 'individual' });
      tx.update(doc(d, 'festivals', 'fLocked', 'bills', 'lockedTrashed'), { deletedAt: serverTimestamp(), deleteReason: 'individual' });
    }));
    await assertFails(updateDoc(doc(db('mem'), 'festivals', 'fOpen', 'bills', 'trashedOld'), { deleteReason: 'individual' }));
    // ...but nothing else changes in a locked festival.
    await assertFails(updateDoc(doc(db('admin'), 'festivals', 'fLocked', 'bills', 'lockedTrashed'), { title: 'x' }));
  });

  test('a big purge (450 writes, one transaction) stays within the rules limits', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const d = ctx.firestore();
      const b = writeBatch(d);
      for (let i = 0; i < 225; i++) {
        const ref = doc(d, 'festivals', 'fDel', 'bills', `p${i}`);
        b.set(ref, billData('fDel', `p${i}`, { isDeleted: true, deleteReason: 'festival' }));
        b.set(doc(ref, 'logs', 'l'), { action: 'created', changedBy: 'mem', changedByUsername: 'mem', timestamp: ago(DAY) });
      }
      await b.commit();
    });
    const d = db('admin');
    await assertSucceeds(runTransaction(d, async (tx) => {
      for (let i = 0; i < 225; i++) {
        tx.delete(doc(d, 'festivals', 'fDel', 'bills', `p${i}`, 'logs', 'l'));
        tx.delete(doc(d, 'festivals', 'fDel', 'bills', `p${i}`));
      }
    }));
  });
});

describe('collections (funds)', () => {
  test('add a collection or refund; amounts are checked', async () => {
    await assertSucceeds(addFund('mem', 'fOpen'));
    await assertSucceeds(addFund('mem', 'fOpen', { amount: -500 }));
    await assertSucceeds(addFund('admin', 'fOpen', { amount: -9999999 }));
    await assertFails(addFund('viewer', 'fOpen'));
    await assertFails(addFund('mem', 'fOpen', { amount: 0 }));
    await assertFails(addFund('mem', 'fOpen', { amount: 12.5 }));
    await assertFails(addFund('mem', 'fOpen', { amount: 12345678 }));
    await assertFails(addFund('mem', 'fOpen', { amount: -12345678 }));
    await assertFails(addFund('mem', 'fOpen', { createdBy: 'mem2' }));
  });

  test('Member deletes own collection within 5 minutes; Admin any time', async () => {
    await assertSucceeds(softDelete('mem', 'fOpen', 'funds', 'fund4'));
    await assertFails(softDelete('mem', 'fOpen', 'funds', 'fund6'));
    await assertFails(softDelete('mem2', 'fOpen', 'funds', 'fund6'));
    await assertSucceeds(softDelete('admin', 'fOpen', 'funds', 'fund6'));
  });

  test('restore and purge: Admin only', async () => {
    await assertFails(restoreItem('mem', 'fOpen', 'funds', 'fundTrashed'));
    await assertSucceeds(restoreItem('admin', 'fOpen', 'funds', 'fundTrashed'));
    await assertFails(deleteDoc(doc(db('admin'), 'festivals', 'fOpen', 'funds', 'fund4')));
  });

  test('collections in a locked festival are frozen', async () => {
    await assertFails(addFund('admin', 'fLocked'));
    await assertFails(addFund('mem', 'fAuto'));
    await assertFails(addFund('mem', 'fOld'));
  });
});

describe('receipt / collection logs', () => {
  const entry = (uid, extra = {}) => ({ action: 'edited', changedBy: uid, changedByUsername: uid, timestamp: serverTimestamp(), ...extra });
  const logRef = (d, kind = 'bills', id = 'mem4') => doc(collection(d, 'festivals', 'fOpen', kind, id, 'logs'));

  test('Members and the Admin write their own log entries', async () => {
    await assertSucceeds(setDoc(logRef(db('mem')), entry('mem')));
    await assertSucceeds(setDoc(logRef(db('admin'), 'funds', 'fund4'), entry('admin')));
    await assertFails(setDoc(logRef(db('viewer')), entry('viewer')));
    await assertFails(setDoc(logRef(db('mem')), entry('mem2')));
    await assertFails(setDoc(logRef(db('mem')), entry('mem', { timestamp: ago(0) })));
  });

  test("logs can't be edited; only the Admin deletes (purge)", async () => {
    const ref = (uid) => doc(db(uid), 'festivals', 'fOpen', 'bills', 'mem4', 'logs', 'l1');
    await assertFails(updateDoc(ref('mem'), { action: 'deleted' }));
    await assertFails(updateDoc(ref('admin'), { action: 'deleted' }));
    await assertFails(deleteDoc(ref('mem')));
    await assertSucceeds(deleteDoc(ref('admin')));
  });

  test('no logs in a locked festival', async () => {
    await assertFails(setDoc(doc(collection(db('admin'), 'festivals', 'fLocked', 'bills', 'lockedBill', 'logs')), entry('admin')));
  });
});

describe('locked festivals: nothing inside can be written, even by the Admin', () => {
  for (const fid of ['fLocked', 'fAuto', 'fOld']) {
    test(`${fid}: receipts, collections, notes, to-dos, memories`, async () => {
      await assertFails(addBill('admin', fid));
      await assertFails(addBill('mem', fid));
      await assertFails(addFund('admin', fid));
      await assertFails(hubCreate('admin', fid, 'notes', { title: 'T', content: 'C', updatedAt: serverTimestamp() }));
      await assertFails(hubCreate('admin', fid, 'todos', { title: 'T', items: {} }));
      await assertFails(hubCreate('admin', fid, 'memories', { imageUrl: 'u', caption: '' }, 'slot2'));
    });
  }

  test('existing items in a locked festival', async () => {
    await assertFails(editBill('admin', 'fLocked', 'lockedBill'));
    await assertFails(editBill('mem', 'fLocked', 'lockedBill'));
    await assertFails(softDelete('admin', 'fLocked', 'bills', 'lockedBill'));
    await assertFails(settle('admin', 'fLocked', 'lockedBill'));
    await assertFails(settle('mem', 'fLocked', 'lockedBill'));
    await assertFails(hubUpdate('admin', 'fLocked', 'notes', 'lockedNote', { title: 'x' }));
    await assertFails(hubDelete('admin', 'fLocked', 'notes', 'lockedNote'));
    await assertFails(hubUpdate('mem', 'fLocked', 'todos', 'lockedTodo', { 'items.a.isDone': true, 'items.a.completedByName': 'mem' }));
    await assertFails(hubDelete('admin', 'fLocked', 'memories', 'slot1'));
    await assertFails(hubDelete('mem', 'fLocked', 'memories', 'slot1'));
  });

  test('nothing can be added to a festival in Trash', async () => {
    await assertFails(addBill('admin', 'fDel'));
    await assertFails(hubCreate('admin', 'fDel', 'notes', { title: 'T', content: 'C' }));
  });
});

describe('notes', () => {
  const note = { title: 'T', content: 'C', updatedAt: serverTimestamp() };

  test('Members and the Admin add notes; Viewers cannot', async () => {
    await assertSucceeds(hubCreate('mem', 'fOpen', 'notes', note));
    await assertSucceeds(hubCreate('admin', 'fOpen', 'notes', note));
    await assertFails(hubCreate('viewer', 'fOpen', 'notes', note));
    await assertFails(hubCreate('mem', 'fOpen', 'notes', { ...note, createdBy: 'mem2' }));
    await assertFails(hubCreate('mem', 'fOpen', 'notes', { ...note, createdAt: ago(0) }));
  });

  test('creator edits/deletes within 1 hour; Admin always; others never', async () => {
    const edit = { title: 'New', content: 'C', updatedAt: serverTimestamp() };
    await assertSucceeds(hubUpdate('mem', 'fOpen', 'notes', 'note30', edit));
    await assertFails(hubUpdate('mem', 'fOpen', 'notes', 'note2h', edit));
    await assertFails(hubUpdate('mem2', 'fOpen', 'notes', 'note30', edit));
    await assertFails(hubUpdate('viewer', 'fOpen', 'notes', 'note30', edit));
    await assertSucceeds(hubUpdate('admin', 'fOpen', 'notes', 'note2h', edit));
    await assertFails(hubUpdate('mem', 'fOpen', 'notes', 'note30', { createdBy: 'mem2' }));
    await assertFails(hubDelete('mem2', 'fOpen', 'notes', 'note30'));
    await assertFails(hubDelete('mem', 'fOpen', 'notes', 'note2h'));
    await assertSucceeds(hubDelete('mem', 'fOpen', 'notes', 'note30'));
    await assertSucceeds(hubDelete('admin', 'fOpen', 'notes', 'note2h'));
  });

  test('purge removes notes of a festival in Trash (Admin)', async () => {
    await assertFails(deleteDoc(doc(db('mem'), 'festivals', 'fDel', 'notes', 'delNote')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'festivals', 'fDel', 'notes', 'delNote')));
  });
});

describe('to-dos', () => {
  const tick = (uid, groupId, id = 'a') =>
    hubUpdate(uid, 'fOpen', 'todos', groupId, { [`items.${id}.isDone`]: true, [`items.${id}.completedByName`]: uid });
  const newItem = { text: 'New', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '', createdAt: serverTimestamp(), order: 2 };

  test('create a group: items must be a map (v3.9)', async () => {
    await assertSucceeds(hubCreate('mem', 'fOpen', 'todos', { title: 'T', items: { x: newItem } }));
    await assertFails(hubCreate('mem', 'fOpen', 'todos', { title: 'T', items: [{ ...newItem, createdAt: ago(0) }] }));
    await assertFails(hubCreate('viewer', 'fOpen', 'todos', { title: 'T', items: {} }));
  });

  test('anyone who can write ticks items; Viewers cannot', async () => {
    await assertSucceeds(tick('mem2', 'todo2h'));
    await assertSucceeds(tick('mem', 'todo2h', 'b'));
    await assertSucceeds(tick('admin', 'todo30'));
    await assertFails(tick('viewer', 'todo30'));
    // Whole-group tick.
    await assertSucceeds(hubUpdate('mem2', 'fOpen', 'todos', 'todo2h', {
      'items.a.isDone': false, 'items.a.completedByName': '', 'items.b.isDone': false, 'items.b.completedByName': '',
    }));
  });

  test('non-managers cannot add, remove or rename', async () => {
    await assertFails(hubUpdate('mem2', 'fOpen', 'todos', 'todo30', { 'items.c': newItem }));
    await assertFails(hubUpdate('mem2', 'fOpen', 'todos', 'todo30', { 'items.a': deleteField() }));
    await assertFails(hubUpdate('mem2', 'fOpen', 'todos', 'todo30', { title: 'x' }));
    await assertFails(hubUpdate('mem', 'fOpen', 'todos', 'todo2h', { 'items.c': newItem })); // creator, after 1 h
  });

  test('creator within 1 hour (and the Admin) add, remove and rename', async () => {
    await assertSucceeds(hubUpdate('mem', 'fOpen', 'todos', 'todo30', { 'items.c': newItem }));
    await assertSucceeds(hubUpdate('mem', 'fOpen', 'todos', 'todo30', { 'items.a': deleteField() }));
    await assertSucceeds(hubUpdate('mem', 'fOpen', 'todos', 'todo30', { title: 'Renamed' }));
    await assertSucceeds(hubUpdate('admin', 'fOpen', 'todos', 'todo2h', { 'items.c': newItem }));
    await assertSucceeds(hubDelete('admin', 'fOpen', 'todos', 'todo2h'));
    await assertFails(hubDelete('mem2', 'fOpen', 'todos', 'todo30'));
    await assertSucceeds(hubDelete('mem', 'fOpen', 'todos', 'todo30'));
  });

  test('an old array group converts to a map on its first tick', async () => {
    const converted = {
      l0: { text: 'Chairs', isDone: true, createdBy: 'mem', creatorName: 'mem', completedByName: 'mem2' },
      l1: { text: 'Lights', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '' },
    };
    await assertSucceeds(hubUpdate('mem2', 'fOpen', 'todos', 'todoArray', { items: converted }));
  });

  test('an old (v3.8) app writing the array format is refused', async () => {
    await assertFails(hubUpdate('mem2', 'fOpen', 'todos', 'todoArray', {
      items: [
        { text: 'Chairs', isDone: true, createdBy: 'mem', creatorName: 'mem', completedByName: 'mem2' },
        { text: 'Lights', isDone: false, createdBy: 'mem', creatorName: 'mem', completedByName: '' },
      ],
    }));
  });
});

describe('memories', () => {
  const mem = { imageUrl: 'https://example.com/m.jpg', caption: '' };

  test('only slot1 / slot2, only when free', async () => {
    await assertSucceeds(hubCreate('mem', 'fOpen', 'memories', mem, 'slot2'));
    await assertFails(hubCreate('mem', 'fOpen', 'memories', mem, 'slot3'));
    await assertFails(hubCreate('mem', 'fOpen', 'memories', mem)); // auto id
    await assertFails(hubCreate('mem', 'fOpen', 'memories', mem, 'slot1')); // taken: would be an overwrite
    await assertFails(hubCreate('viewer', 'fOpen', 'memories', mem, 'slot2'));
  });

  test('memories are never edited', async () => {
    await assertFails(hubUpdate('admin', 'fOpen', 'memories', 'slot1', { caption: 'x' }));
  });

  test('delete: creator within 1 hour, or the Admin', async () => {
    await assertFails(hubDelete('mem2', 'fOpen', 'memories', 'slot1'));
    await assertFails(hubDelete('viewer', 'fOpen', 'memories', 'slot1'));
    await assertSucceeds(hubDelete('mem', 'fOpen', 'memories', 'slot1'));
  });

  test('the Admin deletes any memory', async () => {
    await assertSucceeds(hubDelete('admin', 'fOpen', 'memories', 'slot1'));
  });
});

describe('vendors', () => {
  const vendor = (uid, extra = {}) => ({ name: 'V', phone: '', notes: '', createdBy: uid, creatorName: uid, createdAt: serverTimestamp(), ...extra });

  test('Members and the Admin add vendors; Viewers cannot', async () => {
    await assertSucceeds(setDoc(doc(collection(db('mem'), 'vendors')), vendor('mem')));
    await assertSucceeds(setDoc(doc(collection(db('admin'), 'vendors')), vendor('admin')));
    await assertFails(setDoc(doc(collection(db('viewer'), 'vendors')), vendor('viewer')));
    await assertFails(setDoc(doc(collection(db('mem'), 'vendors')), vendor('mem2')));
    await assertFails(setDoc(doc(collection(db('mem'), 'vendors')), vendor('mem', { createdAt: ago(0) })));
  });

  test('creator within 1 hour or the Admin delete', async () => {
    await assertFails(deleteDoc(doc(db('mem2'), 'vendors', 'v30')));
    await assertFails(deleteDoc(doc(db('mem'), 'vendors', 'v2h')));
    await assertSucceeds(deleteDoc(doc(db('mem'), 'vendors', 'v30')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'vendors', 'v2h')));
  });

  test('vendors are global: the festival lock does not apply', async () => {
    await assertSucceeds(updateDoc(doc(db('admin'), 'vendors', 'v2h'), { phone: '0' }));
    await assertFails(updateDoc(doc(db('admin'), 'vendors', 'v2h'), { createdBy: 'admin' }));
  });
});

describe('member contacts', () => {
  test('Admin only', async () => {
    const c = { name: 'N', phone: '', designation: 'Member', createdBy: 'admin', createdAt: serverTimestamp() };
    await assertSucceeds(setDoc(doc(collection(db('admin'), 'member_contacts')), c));
    await assertSucceeds(updateDoc(doc(db('admin'), 'member_contacts', 'c1'), { designation: 'Secretary' }));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'member_contacts', 'c1')));
    await assertFails(setDoc(doc(collection(db('mem'), 'member_contacts')), c));
    await assertFails(updateDoc(doc(db('mem'), 'member_contacts', 'c1'), { designation: 'Secretary' }));
  });
});
