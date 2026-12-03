'use strict';

// Restores a backup made by backup.js.
//
// Usage:
//   npm run restore -- <backup-folder>                       dry run, everything
//   npm run restore -- <backup-folder> --verbose             dry run, also lists document IDs
//   npm run restore -- <backup-folder> --collection festivals/<id>/bills
//   npm run restore -- <backup-folder> --collection festivals --recursive
//   npm run restore -- <backup-folder> ... --confirm         really writes
//
// <backup-folder> can be a full path or just the folder name inside <repo>/backups.
// Dry run is the default. Writes happen only with --confirm, in batches of 400.
// Each document is written whole (set, not merge), so it matches the backup exactly.
// Nothing is ever deleted: documents that are not in the backup stay as they are.

const fs = require('fs');
const path = require('path');
const { BACKUPS_DIR, MANIFEST_FILE, fail, initFirestore, decodeValue } = require('./common');

const BATCH_SIZE = 400;
const DAILY_FREE_WRITES = 20000;

function usage() {
  return (
    'Usage: npm run restore -- <backup-folder> [--collection <path>] [--recursive] [--verbose] [--confirm]\n' +
    'See tools/backup/README.md.'
  );
}

function parseArgs(argv) {
  const opts = { folder: null, collection: null, recursive: false, confirm: false, verbose: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--confirm') opts.confirm = true;
    else if (a === '--recursive') opts.recursive = true;
    else if (a === '--verbose') opts.verbose = true;
    else if (a === '--collection') {
      opts.collection = argv[++i];
      if (!opts.collection || opts.collection.startsWith('--')) fail(`--collection needs a path.\n${usage()}`);
    } else if (a.startsWith('--')) fail(`Unknown option ${a}\n${usage()}`);
    else if (!opts.folder) opts.folder = a;
    else fail(`Unexpected argument ${a}\n${usage()}`);
  }
  if (!opts.folder) fail(`Give the backup folder to restore.\n${usage()}`);
  if (opts.recursive && !opts.collection) fail('--recursive only makes sense with --collection.');
  if (opts.collection) {
    opts.collection = opts.collection.replace(/^\/+|\/+$/g, '');
    if (opts.collection.split('/').length % 2 !== 1) {
      fail(`"${opts.collection}" is not a collection path (it should look like festivals or festivals/<id>/bills).`);
    }
  }
  return opts;
}

function resolveFolder(arg) {
  const candidates = [path.resolve(arg), path.join(BACKUPS_DIR, arg)];
  for (const c of candidates) {
    if (fs.existsSync(c) && fs.statSync(c).isDirectory()) return c;
  }
  fail(`Backup folder not found: ${arg}\nLooked in:\n  ${candidates.join('\n  ')}`);
}

function loadBackup(dir) {
  let manifest = null;
  const manifestPath = path.join(dir, MANIFEST_FILE);
  if (fs.existsSync(manifestPath)) manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));

  const files = manifest
    ? manifest.collections.map((c) => c.file)
    : fs.readdirSync(dir).filter((f) => f.endsWith('.json') && f !== MANIFEST_FILE);

  const collections = files.map((file) => {
    const body = JSON.parse(fs.readFileSync(path.join(dir, file), 'utf8'));
    if (typeof body.path !== 'string' || typeof body.documents !== 'object') {
      fail(`${file} is not a backup collection file.`);
    }
    return { path: body.path, documents: body.documents, file };
  });
  collections.sort((a, b) => a.path.localeCompare(b.path));
  return { manifest, collections };
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const dir = resolveFolder(opts.folder);
  const { manifest, collections } = loadBackup(dir);

  const selected = collections.filter((c) => {
    if (!opts.collection) return true;
    if (c.path === opts.collection) return true;
    return opts.recursive && c.path.startsWith(opts.collection + '/');
  });
  if (selected.length === 0) {
    fail(
      `No collection "${opts.collection}" in this backup.` +
        (opts.recursive ? '' : ' (Add --recursive to include its subcollections.)')
    );
  }

  const { db, projectId, target } = initFirestore();

  console.log(`Backup:  ${dir}`);
  if (manifest) console.log(`         taken ${manifest.createdAt} from project ${manifest.projectId}`);
  console.log(`Target:  ${target}`);
  console.log(`Mode:    ${opts.confirm ? 'WRITE (--confirm)' : 'DRY RUN (nothing will be written)'}`);
  if (opts.collection) {
    console.log(`Only:    ${opts.collection}${opts.recursive ? ' and its subcollections' : ''}`);
  }
  if (manifest && manifest.projectId !== projectId) {
    console.log(`\nWARNING: this backup came from project "${manifest.projectId}", target is "${projectId}".`);
  }

  // ---------- Plan ----------
  const width = Math.max(15, ...selected.map((c) => c.path.length));
  console.log('');
  console.log(`${'Collection path'.padEnd(width)}  Documents`);
  console.log(`${'-'.repeat(width)}  ---------`);
  let total = 0;
  for (const c of selected) {
    const ids = Object.keys(c.documents);
    total += ids.length;
    console.log(`${c.path.padEnd(width)}  ${String(ids.length).padStart(9)}`);
    if (opts.verbose) for (const id of ids) console.log(`    ${id}`);
  }
  console.log(`${'-'.repeat(width)}  ---------`);
  console.log(`${'TOTAL'.padEnd(width)}  ${String(total).padStart(9)}`);
  console.log('');
  console.log(`This would write ${total} document(s) (${total} writes). Existing documents with the same ID are replaced whole.`);
  console.log('Nothing is deleted. Documents that are not in the backup are left alone.');
  if (total > DAILY_FREE_WRITES * 0.9) {
    console.log(`WARNING: that is close to or over the free daily limit of ${DAILY_FREE_WRITES} writes.`);
  }

  if (!opts.confirm) {
    console.log('\nDRY RUN: nothing was written. Add --confirm to write.');
    return;
  }

  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.log(`\nWriting to the ${target} in 10 seconds. Press Ctrl+C now to stop.`);
    await sleep(10000);
  }

  // ---------- Write ----------
  let written = 0;
  let batch = db.batch();
  let inBatch = 0;
  async function flush() {
    if (inBatch === 0) return;
    await batch.commit();
    written += inBatch;
    console.log(`  written ${written}/${total}`);
    batch = db.batch();
    inBatch = 0;
  }

  for (const c of selected) {
    const colRef = db.collection(c.path);
    for (const [id, data] of Object.entries(c.documents)) {
      batch.set(colRef.doc(id), decodeValue(data, db));
      inBatch++;
      if (inBatch === BATCH_SIZE) await flush();
    }
  }
  await flush();

  console.log(`\nDone. Wrote ${written} document(s) to the ${target}.`);
}

main().catch((e) => fail(e && e.stack ? e.stack : String(e)));
