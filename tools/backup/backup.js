'use strict';

// Backs up the whole Firestore database to <repo>/backups/<YYYY-MM-DD_HHmm>/.
//
// Layout: one JSON file per collection path, plus manifest.json.
//   festivals.json                      -> collection "festivals"
//   festivals__<id>__bills.json         -> collection "festivals/<id>/bills"
// Each file is: { "path": "...", "parentExists": true|false|null, "count": N,
//                 "documents": { "<docId>": { ...fields } } }
// Special types are tagged, e.g. {"__type":"timestamp","seconds":…,"nanos":…}.
//
// Usage: npm run backup

const fs = require('fs');
const path = require('path');
const {
  BACKUPS_DIR,
  MANIFEST_FILE,
  BACKUP_FORMAT,
  fail,
  initFirestore,
  encodeValue,
  fileNameForPath,
} = require('./common');

const PARALLEL = 10;

function pad(n) {
  return String(n).padStart(2, '0');
}

function folderName(d) {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}_${pad(d.getHours())}${pad(d.getMinutes())}`;
}

function pickOutputDir(now) {
  const base = folderName(now);
  let name = base;
  for (let i = 2; fs.existsSync(path.join(BACKUPS_DIR, name)); i++) name = `${base}_${i}`;
  return name;
}

/** Runs fn over items, at most `limit` at a time. */
async function mapLimited(items, limit, fn) {
  const results = new Array(items.length);
  let next = 0;
  async function worker() {
    while (next < items.length) {
      const i = next++;
      results[i] = await fn(items[i]);
    }
  }
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
  return results;
}

async function main() {
  const started = Date.now();
  const { db, projectId, target } = initFirestore();

  console.log(`Backing up ${target}`);

  const stats = { reads: 0 };
  const collections = []; // { path, parentExists, documents }
  const usedFileNames = new Set();

  async function walkCollection(colRef, parentExists) {
    const snap = await colRef.get();
    stats.reads += Math.max(1, snap.size); // an empty query still costs one read

    const documents = {};
    for (const doc of snap.docs) documents[doc.id] = encodeValue(doc.data());
    collections.push({ path: colRef.path, parentExists, documents });

    // listDocuments() also returns "missing" parents whose subcollections still
    // hold data (for example logs left behind by an old permanent delete).
    const refs = await colRef.listDocuments();
    stats.reads += Math.max(1, refs.length);

    await mapLimited(refs, PARALLEL, async (ref) => {
      const subs = await ref.listCollections();
      stats.reads += 1;
      const exists = Object.prototype.hasOwnProperty.call(documents, ref.id);
      for (const sub of subs) await walkCollection(sub, exists);
    });
  }

  const topLevel = await db.listCollections();
  stats.reads += 1;
  for (const col of topLevel) await walkCollection(col, null);

  collections.sort((a, b) => a.path.localeCompare(b.path));

  // Write to a ".partial" folder first, so a failed run never looks like a finished backup.
  fs.mkdirSync(BACKUPS_DIR, { recursive: true });
  const name = pickOutputDir(new Date(started));
  const finalDir = path.join(BACKUPS_DIR, name);
  const tmpDir = `${finalDir}.partial`;
  fs.rmSync(tmpDir, { recursive: true, force: true });
  fs.mkdirSync(tmpDir);

  const manifest = {
    format: BACKUP_FORMAT,
    projectId,
    target,
    createdAt: new Date(started).toISOString(),
    totalDocuments: 0,
    collections: [],
  };

  for (const c of collections) {
    let file = fileNameForPath(c.path);
    for (let i = 2; usedFileNames.has(file.toLowerCase()); i++) {
      file = fileNameForPath(c.path).replace(/\.json$/, `__${i}.json`);
    }
    usedFileNames.add(file.toLowerCase());

    const ids = Object.keys(c.documents).sort();
    const sorted = {};
    for (const id of ids) sorted[id] = c.documents[id];

    const body = { path: c.path, parentExists: c.parentExists, count: ids.length, documents: sorted };
    fs.writeFileSync(path.join(tmpDir, file), JSON.stringify(body, null, 2));

    manifest.collections.push({ path: c.path, file, count: ids.length, parentExists: c.parentExists });
    manifest.totalDocuments += ids.length;
  }

  fs.writeFileSync(path.join(tmpDir, MANIFEST_FILE), JSON.stringify(manifest, null, 2));
  fs.renameSync(tmpDir, finalDir);

  // ---------- Summary ----------
  const width = Math.max(15, ...manifest.collections.map((c) => c.path.length));
  console.log('');
  console.log(`${'Collection path'.padEnd(width)}  Documents`);
  console.log(`${'-'.repeat(width)}  ---------`);
  for (const c of manifest.collections) {
    const note = c.parentExists === false ? '  (parent document missing)' : '';
    console.log(`${c.path.padEnd(width)}  ${String(c.count).padStart(9)}${note}`);
  }
  console.log(`${'-'.repeat(width)}  ---------`);
  console.log(`${'TOTAL'.padEnd(width)}  ${String(manifest.totalDocuments).padStart(9)}`);
  console.log('');

  const orphans = manifest.collections.filter((c) => c.parentExists === false);
  if (orphans.length) {
    console.log(
      `Note: ${orphans.length} collection(s) sit under a document that no longer exists ` +
        '(left behind by an old permanent delete). They are backed up as they are.'
    );
  }
  console.log(`Collections: ${manifest.collections.length}`);
  console.log(`Documents:   ${manifest.totalDocuments}`);
  console.log(`Time:        ${((Date.now() - started) / 1000).toFixed(1)} s`);
  console.log(
    `Reads used:  about ${stats.reads} (one per document, plus one per listing call). ` +
      'Daily free limit is 50,000.'
  );
  console.log('');
  console.log(`Saved to: ${finalDir}`);
  console.log('Next: copy this folder to your private Google Drive folder.');
}

main().catch((e) => fail(e && e.stack ? e.stack : String(e)));
