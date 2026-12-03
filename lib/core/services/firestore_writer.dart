// lib/core/services/firestore_writer.dart

import 'package:cloud_firestore/cloud_firestore.dart';

/// Something that queues writes: a [WriteBatch] today, a [Transaction] from
/// T05. Services build their writes against this, so the same code works in
/// both (CONVENTIONS §2, §4).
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

/// Runs [build] against one batch and commits it: every write in it happens,
/// or none does.
Future<void> commitBatch(FirebaseFirestore firestore, void Function(FirestoreWriter w) build) async {
  final batch = firestore.batch();
  build(BatchWriter(batch));
  await batch.commit();
}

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
