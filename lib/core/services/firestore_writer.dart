// lib/core/services/firestore_writer.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/constants/app_limits.dart';

/// Something that queues writes: a [Transaction] for every app save (T05), or
/// a [WriteBatch] for laptop-style bulk jobs. Services build their writes
/// against this, so the same code works in both (CONVENTIONS §2, §4).
abstract class FirestoreWriter {
  void set(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data);
  void update(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data);
  void delete(DocumentReference<Map<String, dynamic>> ref);
}

class BatchWriter implements FirestoreWriter {
  BatchWriter(this.batch);
  final WriteBatch batch;

  @override
  void set(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data) => batch.set(ref, data);

  @override
  void update(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data) => batch.update(ref, data);

  @override
  void delete(DocumentReference<Map<String, dynamic>> ref) => batch.delete(ref);
}

class TransactionWriter implements FirestoreWriter {
  TransactionWriter(this.transaction);
  final Transaction transaction;

  @override
  void set(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data) =>
      transaction.set(ref, data);

  @override
  void update(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data) =>
      transaction.update(ref, data);

  @override
  void delete(DocumentReference<Map<String, dynamic>> ref) => transaction.delete(ref);
}

/// Runs [build] inside ONE Firestore transaction and commits it: every write
/// in it happens, or none does.
///
/// Transactions are never queued offline: they reach the server or fail
/// (D12, CONVENTIONS §2). Use this for every app write, never a plain
/// `set`/`update`/`delete` or a batch.
Future<void> commitWrites(FirebaseFirestore firestore, void Function(FirestoreWriter w) build) =>
    runWriteTransaction<void>(firestore, (tx, w) async => build(w));

/// Like [commitWrites], for saves that must read first (for example a
/// "still exists?" check). Reads go through [tx] (`tx.get`) BEFORE any write.
Future<T> runWriteTransaction<T>(
  FirebaseFirestore firestore,
  Future<T> Function(Transaction tx, FirestoreWriter w) action,
) =>
    firestore.runTransaction<T>(
      (tx) => action(tx, TransactionWriter(tx)),
      timeout: AppLimits.saveTimeout,
    );

/// Queues an audit-log entry under [parent] (`<parent>/logs/{autoId}`), with a
/// server timestamp (CONVENTIONS §4).
void queueLog(
  FirestoreWriter w,
  DocumentReference<Map<String, dynamic>> parent, {
  required String action,
  required String changedBy,
  required String changedByUsername,
  String? reason,
}) {
  w.set(parent.collection('logs').doc(), {
    'action': action,
    'changedBy': changedBy,
    'changedByUsername': changedByUsername,
    'timestamp': FieldValue.serverTimestamp(),
    if (reason != null) 'reason': reason,
  });
}

/// Queues `festivals/{id}.lastActivityAt = server time` (D26, used by T10).
void queueFestivalActivity(FirestoreWriter w, FirebaseFirestore firestore, String festivalId) {
  w.update(firestore.collection('festivals').doc(festivalId), {
    'lastActivityAt': FieldValue.serverTimestamp(),
  });
}

/// One step of a job split over several transactions ([commitInChunks]):
/// [queue] adds exactly [writes] writes. A step is never split, so the writes
/// that belong together (an item and its log) land in the same transaction.
class WriteStep {
  const WriteStep(this.writes, this.queue);
  final int writes;
  final void Function(FirestoreWriter w) queue;
}

/// Commits [steps] in order, as few transactions of at most
/// [AppLimits.maxWritesPerCommit] writes as possible (CONVENTIONS §5).
///
/// Not all-or-nothing: if one transaction fails, the earlier ones stay
/// written and the error is thrown. Jobs built on this must be safe to run
/// again (skip what is already done) and put the step that "finishes" the
/// job (for example the festival doc itself) last.
Future<void> commitInChunks(
  FirebaseFirestore firestore,
  List<WriteStep> steps, {
  void Function(int done, int total)? onProgress,
}) async {
  final total = steps.length;
  onProgress?.call(0, total);
  var i = 0;
  while (i < total) {
    final chunk = <WriteStep>[];
    var writes = 0;
    while (i < total && (chunk.isEmpty || writes + steps[i].writes <= AppLimits.maxWritesPerCommit)) {
      chunk.add(steps[i]);
      writes += steps[i].writes;
      i++;
    }
    await commitWrites(firestore, (w) {
      for (final step in chunk) {
        step.queue(w);
      }
    });
    onProgress?.call(i, total);
  }
}
