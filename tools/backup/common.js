'use strict';

// Shared setup for backup.js and restore.js:
// - loads the service-account key from the path in env var MV_SA_KEY
// - refuses a key stored inside the repo folder (the repo is public)
// - sets up the Firebase Admin SDK
// - converts Firestore special types to tagged JSON and back

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');
const { Timestamp, GeoPoint, DocumentReference } = require('firebase-admin/firestore');

const REPO_ROOT = path.resolve(__dirname, '..', '..');
const BACKUPS_DIR = path.join(REPO_ROOT, 'backups');
const DEFAULT_PROJECT_ID = 'mvmm-app';
const MANIFEST_FILE = 'manifest.json';
const BACKUP_FORMAT = 1;

function fail(message) {
  console.error(`\nERROR: ${message}\n`);
  process.exit(1);
}

/** True when `child` is `parent` itself or somewhere inside it. */
function isInside(parent, child) {
  const norm = (p) => {
    const r = path.resolve(p);
    return process.platform === 'win32' ? r.toLowerCase() : r;
  };
  const rel = path.relative(norm(parent), norm(child));
  return rel === '' || (!rel.startsWith('..') && !path.isAbsolute(rel));
}

/**
 * Sets up the Admin SDK and returns { db, projectId, target }.
 * If FIRESTORE_EMULATOR_HOST is set, it talks to the local emulator and
 * the key is optional; otherwise MV_SA_KEY is required.
 */
function initFirestore() {
  const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
  const keyPath = process.env.MV_SA_KEY;

  if (!keyPath && !emulatorHost) {
    fail(
      'MV_SA_KEY is not set.\n' +
        'Set it to the full path of your service-account key file, for example in PowerShell:\n' +
        '  $env:MV_SA_KEY="C:\\Users\\<you>\\Documents\\mv_secrets\\mv-sa.json"\n' +
        'See tools/backup/README.md.'
    );
  }

  let credential;
  let projectId = process.env.MV_PROJECT_ID || DEFAULT_PROJECT_ID;

  if (keyPath) {
    const resolved = path.resolve(keyPath);
    if (isInside(REPO_ROOT, resolved)) {
      fail(
        `MV_SA_KEY points inside the repo folder:\n  ${resolved}\n` +
          'The repo is public. Move the key outside the repo (for example Documents\\mv_secrets) and update MV_SA_KEY.'
      );
    }
    if (!fs.existsSync(resolved)) {
      fail(`MV_SA_KEY points to a file that does not exist:\n  ${resolved}`);
    }
    let key;
    try {
      key = JSON.parse(fs.readFileSync(resolved, 'utf8'));
    } catch (e) {
      fail(`Could not read the key file as JSON:\n  ${resolved}\n  ${e.message}`);
    }
    if (!key.project_id || !key.client_email || !key.private_key) {
      fail(`The file at MV_SA_KEY does not look like a Firebase service-account key:\n  ${resolved}`);
    }
    credential = admin.credential.cert(key);
    projectId = key.project_id;
  }

  admin.initializeApp(credential ? { credential, projectId } : { projectId });
  const db = admin.firestore();
  const target = emulatorHost
    ? `EMULATOR at ${emulatorHost} (project ${projectId})`
    : `LIVE project ${projectId}`;
  return { db, projectId, target };
}

// ---------- Special types <-> tagged JSON ----------

function encodeValue(v) {
  if (v === null || v === undefined) return null;
  if (v instanceof Timestamp) {
    return { __type: 'timestamp', seconds: v.seconds, nanos: v.nanoseconds };
  }
  if (v instanceof GeoPoint) {
    return { __type: 'geopoint', latitude: v.latitude, longitude: v.longitude };
  }
  if (v instanceof DocumentReference) {
    return { __type: 'reference', path: v.path };
  }
  if (Buffer.isBuffer(v) || v instanceof Uint8Array) {
    return { __type: 'bytes', base64: Buffer.from(v).toString('base64') };
  }
  if (typeof v === 'number' && !Number.isFinite(v)) {
    return { __type: 'number', value: String(v) }; // NaN, Infinity, -Infinity
  }
  if (Array.isArray(v)) return v.map(encodeValue);
  if (typeof v === 'object') {
    const out = {};
    for (const [k, val] of Object.entries(v)) out[k] = encodeValue(val);
    return out;
  }
  return v; // string, number, boolean
}

function decodeValue(v, db) {
  if (v === null || v === undefined) return null;
  if (Array.isArray(v)) return v.map((x) => decodeValue(x, db));
  if (typeof v === 'object') {
    switch (v.__type) {
      case 'timestamp':
        return new Timestamp(v.seconds, v.nanos);
      case 'geopoint':
        return new GeoPoint(v.latitude, v.longitude);
      case 'reference':
        return db.doc(v.path);
      case 'bytes':
        return Buffer.from(v.base64, 'base64');
      case 'number':
        return Number(v.value);
      default: {
        const out = {};
        for (const [k, val] of Object.entries(v)) out[k] = decodeValue(val, db);
        return out;
      }
    }
  }
  return v;
}

// ---------- File naming ----------

/**
 * "festivals/abc/bills" -> "festivals__abc__bills.json".
 * The name is only for people; restore reads the real path from inside the file.
 */
function fileNameForPath(collectionPath) {
  return collectionPath.split('/').join('__').replace(/[^A-Za-z0-9_.-]/g, '_') + '.json';
}

module.exports = {
  REPO_ROOT,
  BACKUPS_DIR,
  MANIFEST_FILE,
  BACKUP_FORMAT,
  fail,
  initFirestore,
  encodeValue,
  decodeValue,
  fileNameForPath,
};
