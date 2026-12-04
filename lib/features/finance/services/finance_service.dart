import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/services/firestore_writer.dart';
import 'package:mv_app/features/finance/models/log_entry_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/utils/festival_lock.dart';

class FinanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const GetOptions _server = GetOptions(source: Source.server);

  /// Every subcollection a festival can have (CONVENTIONS §5). A permanent
  /// delete empties all of them. `logs` is for festival events (T10).
  static const List<String> _festivalSubcollections = ['bills', 'funds', 'notes', 'todos', 'memories', 'logs'];

  DocumentReference<Map<String, dynamic>> _festivalRef(String festivalId) =>
      _firestore.collection('festivals').doc(festivalId);

  // --- Festival Methods ---
  Stream<List<FestivalModel>> getFestivalsStream(int year) {
    return _firestore
        .collection('festivals')
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        // Removed orderBy to avoid requiring a composite index in Firebase Console
        .snapshots()
        .map((snapshot) {
      final festivals = snapshot.docs.map((doc) => FestivalModel.fromFirestore(doc)).toList();
      // Sort in memory by createdAt ascending (creation order)
      festivals.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return festivals;
    });
  }

  Future<void> addFestival({
    required String name,
    required int year,
    required String type,
    required String createdBy,
    String iconName = 'event',
  }) =>
      commitWrites(_firestore, (w) => _queueAddFestival(w,
          name: name, year: year, type: type, createdBy: createdBy, iconName: iconName));

  void _queueAddFestival(
    FirestoreWriter w, {
    required String name,
    required int year,
    required String type,
    required String createdBy,
    required String iconName,
  }) {
    final docRef = _firestore.collection('festivals').doc();
    final festival = FestivalModel(
      id: docRef.id,
      name: name,
      year: year,
      type: type,
      isDeleted: false,
      createdBy: createdBy,
      createdAt: DateTime.now(), // not stored: toCreateMap uses server time
      iconName: iconName,
      isPinned: false,
    );
    w.set(docRef, festival.toCreateMap());
  }

  /// Clones [sources] into [year] in ONE transaction (D18): each clone gets
  /// the name, icon and type only. Nothing inside a festival is copied, and
  /// it starts unpinned. The caller removes names that already exist.
  Future<void> cloneFestivals({
    required List<FestivalModel> sources,
    required int year,
    required String createdBy,
  }) =>
      commitWrites(_firestore, (w) {
        for (final source in sources) {
          _queueAddFestival(w,
              name: source.name,
              year: year,
              type: source.type,
              createdBy: createdBy,
              iconName: source.iconName);
        }
      });

  Future<void> updateFestival({
    required String festivalId,
    required String newName,
    String? iconName,
  }) async {
    final Map<String, dynamic> data = {
      'name': newName,
      'nameLower': FestivalModel.nameLowerOf(newName),
    };
    if (iconName != null) {
      data['iconName'] = iconName;
    }
    await commitWrites(_firestore, (w) => w.update(_firestore.collection('festivals').doc(festivalId), data));
  }

  Future<void> togglePinFestival({
    required String festivalId,
    required bool isPinned,
  }) async {
    // Queries can't run inside a transaction: read the pinned list from the
    // server first, then write everything in one transaction (T05).
    final List<DocumentReference<Map<String, dynamic>>> toUnpin = [];
    if (isPinned) {
      final currentlyPinned = await _firestore
          .collection('festivals')
          .where('isPinned', isEqualTo: true)
          .get(const GetOptions(source: Source.server));
      for (var doc in currentlyPinned.docs) {
        if (doc.id != festivalId) toUnpin.add(doc.reference);
      }
    }

    final targetRef = _firestore.collection('festivals').doc(festivalId);
    await commitWrites(_firestore, (w) {
      for (final ref in toUnpin) {
        w.update(ref, {'isPinned': false});
      }
      w.update(targetRef, {'isPinned': isPinned});
    });
  }

  /// Moves a festival to Trash (T09, D21-D22). Every receipt and collection
  /// in it that isn't already deleted is marked `deleteReason: 'festival'`
  /// (with a 'deleted' log), so restoring the festival brings back exactly
  /// those. Notes, to-dos and memories are left as they are: they're hidden
  /// because the festival is.
  ///
  /// Split into transactions of at most 450 writes, festival doc last. Safe
  /// to run again after a failure: already-deleted items are skipped.
  Future<void> deleteFestival({
    required String festivalId,
    required String deletedBy,
    required String deletedByUsername,
  }) async {
    final festRef = _festivalRef(festivalId);
    // A locked festival can't be deleted: the Admin unlocks it first (T10).
    ensureFestivalWritable(await festRef.get(_server));
    final bills = await festRef.collection('bills').where('isDeleted', isEqualTo: false).get(_server);
    final funds = await festRef.collection('funds').where('isDeleted', isEqualTo: false).get(_server);

    await commitInChunks(_firestore, [
      for (final doc in [...bills.docs, ...funds.docs])
        WriteStep(2, (w) {
          w.update(doc.reference, _deletedFields(deletedByUsername, DeleteReason.festival));
          queueLog(w, doc.reference, action: 'deleted', changedBy: deletedBy, changedByUsername: deletedByUsername);
        }),
      WriteStep(1, (w) => w.update(festRef, {
            'isDeleted': true,
            'deletedAt': FieldValue.serverTimestamp(),
            'deletedBy': deletedByUsername,
          })),
    ]);
  }

  /// Brings a festival back from Trash with the receipts and collections that
  /// were deleted WITH it (each gets a 'restored' log). Items deleted on
  /// their own stay in Trash (D22). Chunked, festival doc last, safe to re-run.
  Future<void> restoreFestival({
    required String festivalId,
    required String restoredBy,
    required String restoredByUsername,
  }) async {
    final festRef = _festivalRef(festivalId);
    final fest = await festRef.get(_server);
    if (!fest.exists) throw const SafeSaveException('This festival no longer exists.');

    final bills = await _deletedWithFestival(festRef.collection('bills'));
    final funds = await _deletedWithFestival(festRef.collection('funds'));

    await commitInChunks(_firestore, [
      for (final doc in [...bills, ...funds])
        WriteStep(2, (w) {
          w.update(doc.reference, _restoredFields(restoredBy));
          queueLog(w, doc.reference, action: 'restored', changedBy: restoredBy, changedByUsername: restoredByUsername);
        }),
      WriteStep(1, (w) => w.update(festRef, {
            'isDeleted': false,
            'deletedAt': null,
            'deletedBy': null,
            'lastActivityAt': FieldValue.serverTimestamp(),
          })),
    ]);
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _deletedWithFestival(
      CollectionReference<Map<String, dynamic>> col) async {
    final snap = await col
        .where('isDeleted', isEqualTo: true)
        .where('deleteReason', isEqualTo: DeleteReason.festival)
        .get(_server);
    return snap.docs;
  }

  /// Fields set on every soft delete (CONVENTIONS §5).
  Map<String, dynamic> _deletedFields(String deletedByUsername, String reason) => {
        'isDeleted': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'deletedBy': deletedByUsername,
        'deleteReason': reason,
      };

  /// Fields set when a receipt or collection comes back from Trash.
  Map<String, dynamic> _restoredFields(String restoredBy) => {
        'isDeleted': false,
        'deletedAt': null,
        'deletedBy': null,
        'deleteReason': null,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastEditedBy': restoredBy,
      };

  // ---------------------------------------------------------------------------
  // Festival lock (T10, D25-D28). Admin only (the screens show these to the
  // Admin; rules come in T12). Each is one transaction with a festival log.
  // ---------------------------------------------------------------------------

  /// Locks a festival for everyone (D27). Doesn't change `lastActivityAt`.
  Future<void> lockFestival({
    required String festivalId,
    required String lockedBy,
    required String lockedByUsername,
  }) {
    final festRef = _festivalRef(festivalId);
    return runWriteTransaction<void>(_firestore, (tx, w) async {
      final fest = await tx.get(festRef);
      if (!fest.exists) throw const SafeSaveException('This festival no longer exists.');
      if (fest.data()?['isLocked'] == true) throw const SafeSaveException('This festival is already locked.');
      w.update(festRef, {
        'isLocked': true,
        'lockedAt': FieldValue.serverTimestamp(),
        'lockedBy': lockedByUsername,
      });
      queueLog(w, festRef, action: 'locked', changedBy: lockedBy, changedByUsername: lockedByUsername);
    });
  }

  /// Unlocks a festival, whether the Admin locked it or it auto-locked (D25).
  /// `unlockedAt` restarts the 30-day inactivity clock (D26).
  Future<void> unlockFestival({
    required String festivalId,
    required String reason,
    required String unlockedBy,
    required String unlockedByUsername,
  }) {
    final festRef = _festivalRef(festivalId);
    return runWriteTransaction<void>(_firestore, (tx, w) async {
      final fest = await tx.get(festRef);
      if (!fest.exists) throw const SafeSaveException('This festival no longer exists.');
      w.update(festRef, {
        'isLocked': false,
        'unlockedAt': FieldValue.serverTimestamp(),
      });
      queueLog(w, festRef,
          action: 'unlocked', changedBy: unlockedBy, changedByUsername: unlockedByUsername, reason: reason);
    });
  }

  // --- End of Festival Methods ---

  /// This year's receipts across all festivals, filtered on the server
  /// (index: bills collection-group isDeleted + year, T08).
  Stream<List<FestivalBillModel>> getAllBillsStream(int year) {
    return _firestore
        .collectionGroup('bills')
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .where((doc) => doc.reference.path.startsWith('festivals/'))
          .map((doc) => FestivalBillModel.fromFirestore(doc))
          .toList();
    });
  }

  /// This year's collections across all festivals, filtered on the server
  /// (index: funds collection-group isDeleted + year, T08).
  Stream<List<FestivalFundModel>> getAllFestivalFundsStream(int year) {
    return _firestore
        .collectionGroup('funds')
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .where((doc) => doc.reference.path.startsWith('festivals/'))
          .map((doc) => FestivalFundModel.fromFirestore(doc))
          .toList();
    });
  }

  // --- New Festival Hub Methods (v3.0 Nested Tree Architecture) ---

  Stream<FestivalModel> getFestivalStream(String festivalId) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .snapshots()
        .map((doc) => FestivalModel.fromFirestore(doc));
  }

  /// Festivals with the same name (any capitalisation) in every year. Uses
  /// the stored `nameLower` field, so only matching festivals are read (T08).
  Stream<List<FestivalModel>> getSameNamedFestivalsStream(String name) {
    return _firestore
        .collection('festivals')
        .where('nameLower', isEqualTo: FestivalModel.nameLowerOf(name))
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => FestivalModel.fromFirestore(doc)).toList());
  }

  Stream<List<FestivalBillModel>> getFestivalBillsStream(String festivalId) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      final bills = snapshot.docs.map((doc) => FestivalBillModel.fromFirestore(doc)).toList();
      bills.sort((a, b) => b.receiptDate.compareTo(a.receiptDate)); // Newest first
      return bills;
    });
  }

  Stream<List<FestivalFundModel>> getFestivalFundsStream(String festivalId) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('funds')
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      final funds = snapshot.docs.map((doc) => FestivalFundModel.fromFirestore(doc)).toList();
      funds.sort((a, b) => b.dateReceived.compareTo(a.dateReceived)); // Newest first
      return funds;
    });
  }

  // ---------------------------------------------------------------------------
  // Receipts and collections. Every money change is ONE transaction
  // ([runFestivalWrite]): the festival lock check (T10), the change, its log
  // entry and festivals/{id}.lastActivityAt (CONVENTIONS §4, D26).
  // Transactions are never queued offline (T05, D12). The `queue…` methods
  // add only the change and its log: call them inside [_festivalWrite].
  // ---------------------------------------------------------------------------

  /// [runFestivalWrite] for a write that needs no reads of its own.
  Future<void> _festivalWrite(String festivalId, void Function(FirestoreWriter w) build) =>
      runFestivalWrite<void>(_firestore, festivalId, (tx, w) async => build(w));

  DocumentReference<Map<String, dynamic>> _billRef(String festivalId, String billId) =>
      _firestore.collection('festivals').doc(festivalId).collection('bills').doc(billId);

  DocumentReference<Map<String, dynamic>> _fundRef(String festivalId, String fundId) =>
      _firestore.collection('festivals').doc(festivalId).collection('funds').doc(fundId);

  /// Queues a new receipt + 'created' log. Returns the new id.
  String queueAddFestivalBill(
    FirestoreWriter w, {
    required String festivalId,
    required FestivalBillModel bill,
    required String username,
  }) {
    final docRef = _firestore.collection('festivals').doc(festivalId).collection('bills').doc();
    w.set(docRef, bill.toCreateMap(id: docRef.id, festivalId: festivalId));
    queueLog(w, docRef, action: 'created', changedBy: bill.createdBy, changedByUsername: username);
    return docRef.id;
  }

  Future<String> addFestivalBill({
    required String festivalId,
    required FestivalBillModel bill,
    required String username,
  }) async {
    late String id;
    await _festivalWrite(festivalId, (w) {
      id = queueAddFestivalBill(w, festivalId: festivalId, bill: bill, username: username);
    });
    return id;
  }

  void queueUpdateFestivalBill(
    FirestoreWriter w, {
    required String festivalId,
    required FestivalBillModel bill,
    required String editedBy,
    required String editedByUsername,
  }) {
    final docRef = _billRef(festivalId, bill.id);
    w.update(docRef, bill.toUpdateMap(editedBy: editedBy));
    queueLog(w, docRef, action: 'edited', changedBy: editedBy, changedByUsername: editedByUsername);
  }

  Future<void> updateFestivalBill({
    required String festivalId,
    required FestivalBillModel bill,
    required String editedBy,
    required String editedByUsername,
  }) =>
      _festivalWrite(festivalId, (w) => queueUpdateFestivalBill(w,
          festivalId: festivalId, bill: bill, editedBy: editedBy, editedByUsername: editedByUsername));

  void queueDeleteFestivalBill(
    FirestoreWriter w, {
    required String festivalId,
    required String billId,
    required String deletedBy,
    required String deletedByUsername,
  }) {
    final docRef = _billRef(festivalId, billId);
    w.update(docRef, _deletedFields(deletedByUsername, DeleteReason.individual));
    queueLog(w, docRef, action: 'deleted', changedBy: deletedBy, changedByUsername: deletedByUsername);
  }

  Future<void> deleteFestivalBill({
    required String festivalId,
    required String billId,
    required String deletedBy,
    required String deletedByUsername,
  }) =>
      _festivalWrite(festivalId, (w) => queueDeleteFestivalBill(w,
          festivalId: festivalId, billId: billId, deletedBy: deletedBy, deletedByUsername: deletedByUsername));

  /// Mark a festival bill's reimbursement as settled / paid from fund
  void queueMarkFestivalBillReimbursed(
    FirestoreWriter w, {
    required String festivalId,
    required String billId,
    required String settledBy,
    required String settledByUsername,
  }) {
    final docRef = _billRef(festivalId, billId);
    w.update(docRef, {
      'isReimbursement': false,
      'updatedAt': FieldValue.serverTimestamp(),
      'lastEditedBy': settledBy,
    });
    queueLog(w, docRef, action: 'reimbursement_settled', changedBy: settledBy, changedByUsername: settledByUsername);
  }

  Future<void> markFestivalBillReimbursed({
    required String festivalId,
    required String billId,
    required String settledBy,
    required String settledByUsername,
  }) =>
      _festivalWrite(festivalId, (w) => queueMarkFestivalBillReimbursed(w,
          festivalId: festivalId, billId: billId, settledBy: settledBy, settledByUsername: settledByUsername));

  /// Stream a single festival bill for live updates
  Stream<FestivalBillModel?> getFestivalBillStream({
    required String festivalId,
    required String billId,
  }) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(billId)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return FestivalBillModel.fromFirestore(doc);
    });
  }

  /// Brings one receipt back from Trash, with a 'restored' log. Refused while
  /// its festival is deleted (D22): checked here, not only in the UI.
  Future<void> restoreFestivalBill({
    required String festivalId,
    required String billId,
    required String restoredBy,
    required String restoredByUsername,
  }) =>
      _restoreItem(festivalId, _billRef(festivalId, billId), restoredBy, restoredByUsername);

  Future<void> _restoreItem(
    String festivalId,
    DocumentReference<Map<String, dynamic>> itemRef,
    String restoredBy,
    String restoredByUsername,
  ) =>
      runWriteTransaction<void>(_firestore, (tx, w) async {
        final fest = await tx.get(_festivalRef(festivalId));
        if (!fest.exists) {
          throw const SafeSaveException('Its festival no longer exists.');
        }
        if (fest.data()?['isDeleted'] == true) {
          throw SafeSaveException('Restore ${fest.data()?['name'] ?? 'the festival'} first.');
        }
        // A locked festival takes nothing back either (T10, D27).
        if (isFestivalDataLocked(fest.data()!)) throw const FestivalLockedException();
        final item = await tx.get(itemRef);
        if (!item.exists) {
          throw const SafeSaveException('This item no longer exists.');
        }
        w.update(itemRef, _restoredFields(restoredBy));
        queueLog(w, itemRef, action: 'restored', changedBy: restoredBy, changedByUsername: restoredByUsername);
        queueFestivalActivity(w, _firestore, festivalId);
      });

  // ---------------------------------------------------------------------------
  // Permanent delete (Trash "Delete forever" and the 30-day purge, D23-D24).
  // Firestore never deletes subcollections by itself, so these delete every
  // document underneath first, then the parent. Cloudinary photos are kept
  // (D15). Children are deleted before parents, so a failed run can be
  // repeated and finds whatever is left.
  // ---------------------------------------------------------------------------

  Future<List<DocumentReference<Map<String, dynamic>>>> _logRefs(DocumentReference<Map<String, dynamic>> parent) async {
    final snap = await parent.collection('logs').get(_server);
    return snap.docs.map((d) => d.reference).toList();
  }

  Future<void> _deleteAll(
    List<DocumentReference<Map<String, dynamic>>> refs, {
    void Function(int done, int total)? onProgress,
  }) =>
      commitInChunks(_firestore, [for (final ref in refs) WriteStep(1, (w) => w.delete(ref))], onProgress: onProgress);

  /// Deletes a receipt and its logs for good.
  Future<void> purgeBill({required String festivalId, required String billId}) async {
    final ref = _billRef(festivalId, billId);
    await _deleteAll([...await _logRefs(ref), ref]);
  }

  /// Deletes a collection and its logs for good.
  Future<void> purgeFund({required String festivalId, required String fundId}) async {
    final ref = _fundRef(festivalId, fundId);
    await _deleteAll([...await _logRefs(ref), ref]);
  }

  /// Deletes a festival and EVERYTHING under it for good (D23): every receipt
  /// and collection (individually deleted ones too) with their logs, notes,
  /// to-dos, memories and festival logs, then the festival doc.
  /// [onProgress] gets (documents deleted, total).
  Future<void> purgeFestival(String festivalId, {void Function(int done, int total)? onProgress}) async {
    final festRef = _festivalRef(festivalId);
    final logs = <DocumentReference<Map<String, dynamic>>>[];
    final children = <DocumentReference<Map<String, dynamic>>>[];
    for (final sub in _festivalSubcollections) {
      final snap = await festRef.collection(sub).get(_server);
      for (final doc in snap.docs) {
        if (sub == 'bills' || sub == 'funds') logs.addAll(await _logRefs(doc.reference));
        children.add(doc.reference);
      }
    }
    await _deleteAll([...logs, ...children, festRef], onProgress: onProgress);
  }

  // ---------------------------------------------------------------------------
  // Trash lists (Admin only; T09). Each is one server-filtered query.
  // ---------------------------------------------------------------------------

  /// Festivals in Trash, most recently deleted first.
  Stream<List<FestivalModel>> getDeletedFestivalsStream() {
    return _firestore.collection('festivals').where('isDeleted', isEqualTo: true).snapshots().map((snap) {
      final list = snap.docs.map((d) => FestivalModel.fromFirestore(d)).toList();
      list.sort((a, b) => (b.deletedAt ?? b.createdAt).compareTo(a.deletedAt ?? a.createdAt));
      return list;
    });
  }

  /// Every deleted receipt (individually or with its festival), newest first.
  Stream<List<FestivalBillModel>> getDeletedBillsStream() {
    return _firestore.collectionGroup('bills').where('isDeleted', isEqualTo: true).snapshots().map((snap) {
      final list = snap.docs
          .where((d) => d.reference.path.startsWith('festivals/'))
          .map((d) => FestivalBillModel.fromFirestore(d))
          .toList();
      list.sort((a, b) => (b.deletedAt ?? b.updatedAt).compareTo(a.deletedAt ?? a.updatedAt));
      return list;
    });
  }

  /// Every deleted collection (individually or with its festival), newest first.
  Stream<List<FestivalFundModel>> getDeletedFundsStream() {
    return _firestore.collectionGroup('funds').where('isDeleted', isEqualTo: true).snapshots().map((snap) {
      final list = snap.docs
          .where((d) => d.reference.path.startsWith('festivals/'))
          .map((d) => FestivalFundModel.fromFirestore(d))
          .toList();
      list.sort((a, b) => (b.deletedAt ?? b.updatedAt).compareTo(a.deletedAt ?? a.updatedAt));
      return list;
    });
  }

  /// Log entries under any receipt, collection or festival, oldest first.
  /// [parentPath] is for example `festivals/{f}/bills/{b}`.
  Stream<List<LogEntryModel>> getLogsStream(String parentPath) {
    return _firestore.doc(parentPath).collection('logs').snapshots().map((snapshot) {
      final logs = snapshot.docs.map(LogEntryModel.fromFirestore).toList();
      logs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return logs;
    });
  }

  /// Festival events: lock and unlock, with reasons (T10).
  Stream<List<LogEntryModel>> getFestivalLogsStream(String festivalId) => getLogsStream('festivals/$festivalId');

  Stream<List<LogEntryModel>> getFestivalBillLogsStream({required String festivalId, required String billId}) =>
      getLogsStream('festivals/$festivalId/bills/$billId');

  Stream<List<LogEntryModel>> getFestivalFundLogsStream({required String festivalId, required String fundId}) =>
      getLogsStream('festivals/$festivalId/funds/$fundId');

  /// Queues a new collection + 'created' log (D8). Returns the new id.
  String queueAddFestivalFund(
    FirestoreWriter w, {
    required String festivalId,
    required FestivalFundModel fund,
    required String username,
  }) {
    final docRef = _firestore.collection('festivals').doc(festivalId).collection('funds').doc();
    w.set(docRef, fund.toCreateMap(id: docRef.id, festivalId: festivalId));
    queueLog(w, docRef, action: 'created', changedBy: fund.createdBy, changedByUsername: username);
    return docRef.id;
  }

  Future<String> addFestivalFund({
    required String festivalId,
    required FestivalFundModel fund,
    required String username,
  }) async {
    late String id;
    await _festivalWrite(festivalId, (w) {
      id = queueAddFestivalFund(w, festivalId: festivalId, fund: fund, username: username);
    });
    return id;
  }

  void queueDeleteFestivalFund(
    FirestoreWriter w, {
    required String festivalId,
    required String fundId,
    required String deletedBy,
    required String deletedByUsername,
  }) {
    final docRef = _fundRef(festivalId, fundId);
    w.update(docRef, _deletedFields(deletedByUsername, DeleteReason.individual));
    queueLog(w, docRef, action: 'deleted', changedBy: deletedBy, changedByUsername: deletedByUsername);
  }

  Future<void> deleteFestivalFund({
    required String festivalId,
    required String fundId,
    required String deletedBy,
    required String deletedByUsername,
  }) =>
      _festivalWrite(festivalId, (w) => queueDeleteFestivalFund(w,
          festivalId: festivalId, fundId: fundId, deletedBy: deletedBy, deletedByUsername: deletedByUsername));

  /// Brings one collection back from Trash (D8, D22); same rules as receipts.
  Future<void> restoreFestivalFund({
    required String festivalId,
    required String fundId,
    required String restoredBy,
    required String restoredByUsername,
  }) =>
      _restoreItem(festivalId, _fundRef(festivalId, fundId), restoredBy, restoredByUsername);
}
