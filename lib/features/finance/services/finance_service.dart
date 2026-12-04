import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/services/firestore_writer.dart';
import 'package:mv_app/features/finance/models/log_entry_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';

class FinanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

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

  Future<void> deleteFestival({
    required String festivalId,
  }) async {
    final festRef = _firestore.collection('festivals').doc(festivalId);
    // Server reads first (queries can't run inside a transaction), then one
    // transaction for all the writes (T05).
    const server = GetOptions(source: Source.server);
    final billsSnapshot = await festRef.collection('bills').where('isDeleted', isEqualTo: false).get(server);
    final fundsSnapshot = await festRef.collection('funds').where('isDeleted', isEqualTo: false).get(server);

    await commitWrites(_firestore, (w) {
      w.update(festRef, {'isDeleted': true});
      for (var doc in billsSnapshot.docs) {
        w.update(doc.reference, {'isDeleted': true});
      }
      for (var doc in fundsSnapshot.docs) {
        w.update(doc.reference, {'isDeleted': true});
      }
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
  // Receipts and collections. Every money change is ONE transaction: the
  // change, its log entry and festivals/{id}.lastActivityAt (CONVENTIONS §4,
  // D26). Transactions are never queued offline (T05, D12).
  // ---------------------------------------------------------------------------

  DocumentReference<Map<String, dynamic>> _billRef(String festivalId, String billId) =>
      _firestore.collection('festivals').doc(festivalId).collection('bills').doc(billId);

  DocumentReference<Map<String, dynamic>> _fundRef(String festivalId, String fundId) =>
      _firestore.collection('festivals').doc(festivalId).collection('funds').doc(fundId);

  /// Queues a new receipt + 'created' log + activity. Returns the new id.
  String queueAddFestivalBill(
    FirestoreWriter w, {
    required String festivalId,
    required FestivalBillModel bill,
    required String username,
  }) {
    final docRef = _firestore.collection('festivals').doc(festivalId).collection('bills').doc();
    w.set(docRef, bill.toCreateMap(id: docRef.id, festivalId: festivalId));
    queueLog(w, docRef, action: 'created', changedBy: bill.createdBy, changedByUsername: username);
    queueFestivalActivity(w, _firestore, festivalId);
    return docRef.id;
  }

  Future<String> addFestivalBill({
    required String festivalId,
    required FestivalBillModel bill,
    required String username,
  }) async {
    late String id;
    await commitWrites(_firestore, (w) {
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
    queueFestivalActivity(w, _firestore, festivalId);
  }

  Future<void> updateFestivalBill({
    required String festivalId,
    required FestivalBillModel bill,
    required String editedBy,
    required String editedByUsername,
  }) =>
      commitWrites(_firestore, (w) => queueUpdateFestivalBill(w,
          festivalId: festivalId, bill: bill, editedBy: editedBy, editedByUsername: editedByUsername));

  void queueDeleteFestivalBill(
    FirestoreWriter w, {
    required String festivalId,
    required String billId,
    required String deletedBy,
    required String deletedByUsername,
  }) {
    final docRef = _billRef(festivalId, billId);
    w.update(docRef, {
      'isDeleted': true,
      'deletedBy': deletedByUsername,
      'deletedAt': FieldValue.serverTimestamp(),
    });
    queueLog(w, docRef, action: 'deleted', changedBy: deletedBy, changedByUsername: deletedByUsername);
    queueFestivalActivity(w, _firestore, festivalId);
  }

  Future<void> deleteFestivalBill({
    required String festivalId,
    required String billId,
    required String deletedBy,
    required String deletedByUsername,
  }) =>
      commitWrites(_firestore, (w) => queueDeleteFestivalBill(w,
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
    queueFestivalActivity(w, _firestore, festivalId);
  }

  Future<void> markFestivalBillReimbursed({
    required String festivalId,
    required String billId,
    required String settledBy,
    required String settledByUsername,
  }) =>
      commitWrites(_firestore, (w) => queueMarkFestivalBillReimbursed(w,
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

  /// Restore a soft-deleted festival bill
  void queueRestoreFestivalBill(
    FirestoreWriter w, {
    required String festivalId,
    required String billId,
    required String restoredBy,
    required String restoredByUsername,
  }) {
    final docRef = _billRef(festivalId, billId);
    w.update(docRef, {
      'isDeleted': false,
      'deletedBy': null,
      'deletedAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
      'lastEditedBy': restoredBy,
    });
    queueLog(w, docRef, action: 'restored', changedBy: restoredBy, changedByUsername: restoredByUsername);
    queueFestivalActivity(w, _firestore, festivalId);
  }

  Future<void> restoreFestivalBill({
    required String festivalId,
    required String billId,
    required String restoredBy,
    required String restoredByUsername,
  }) =>
      commitWrites(_firestore, (w) => queueRestoreFestivalBill(w,
          festivalId: festivalId, billId: billId, restoredBy: restoredBy, restoredByUsername: restoredByUsername));

  /// Permanently delete a festival bill from Firestore
  Future<void> permanentlyDeleteFestivalBill({
    required String festivalId,
    required String billId,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(billId);

    await commitWrites(_firestore, (w) => w.delete(docRef));
  }

  /// Stream of all soft-deleted bills across all festivals (index-free)
  Stream<List<FestivalBillModel>> getAllDeletedFestivalBillsStream() {
    return _firestore.collection('festivals').snapshots().asyncMap((festivalSnapshot) async {
      final List<FestivalBillModel> allDeletedBills = [];
      for (var festDoc in festivalSnapshot.docs) {
        final billsSnap = await festDoc.reference
            .collection('bills')
            .where('isDeleted', isEqualTo: true)
            .get();
        for (var billDoc in billsSnap.docs) {
          allDeletedBills.add(FestivalBillModel.fromFirestore(billDoc));
        }
      }
      return allDeletedBills;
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

  Stream<List<LogEntryModel>> getFestivalBillLogsStream({required String festivalId, required String billId}) =>
      getLogsStream('festivals/$festivalId/bills/$billId');

  Stream<List<LogEntryModel>> getFestivalFundLogsStream({required String festivalId, required String fundId}) =>
      getLogsStream('festivals/$festivalId/funds/$fundId');

  /// Queues a new collection + 'created' log + activity (D8). Returns the new id.
  String queueAddFestivalFund(
    FirestoreWriter w, {
    required String festivalId,
    required FestivalFundModel fund,
    required String username,
  }) {
    final docRef = _firestore.collection('festivals').doc(festivalId).collection('funds').doc();
    w.set(docRef, fund.toCreateMap(id: docRef.id, festivalId: festivalId));
    queueLog(w, docRef, action: 'created', changedBy: fund.createdBy, changedByUsername: username);
    queueFestivalActivity(w, _firestore, festivalId);
    return docRef.id;
  }

  Future<String> addFestivalFund({
    required String festivalId,
    required FestivalFundModel fund,
    required String username,
  }) async {
    late String id;
    await commitWrites(_firestore, (w) {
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
    w.update(docRef, {
      'isDeleted': true,
      'deletedBy': deletedByUsername,
      'deletedAt': FieldValue.serverTimestamp(),
    });
    queueLog(w, docRef, action: 'deleted', changedBy: deletedBy, changedByUsername: deletedByUsername);
    queueFestivalActivity(w, _firestore, festivalId);
  }

  Future<void> deleteFestivalFund({
    required String festivalId,
    required String fundId,
    required String deletedBy,
    required String deletedByUsername,
  }) =>
      commitWrites(_firestore, (w) => queueDeleteFestivalFund(w,
          festivalId: festivalId, fundId: fundId, deletedBy: deletedBy, deletedByUsername: deletedByUsername));

  /// Restore a soft-deleted collection (used by Trash in T09).
  void queueRestoreFestivalFund(
    FirestoreWriter w, {
    required String festivalId,
    required String fundId,
    required String restoredBy,
    required String restoredByUsername,
  }) {
    final docRef = _fundRef(festivalId, fundId);
    w.update(docRef, {
      'isDeleted': false,
      'deletedBy': null,
      'deletedAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
      'lastEditedBy': restoredBy,
    });
    queueLog(w, docRef, action: 'restored', changedBy: restoredBy, changedByUsername: restoredByUsername);
    queueFestivalActivity(w, _firestore, festivalId);
  }

  Future<void> restoreFestivalFund({
    required String festivalId,
    required String fundId,
    required String restoredBy,
    required String restoredByUsername,
  }) =>
      commitWrites(_firestore, (w) => queueRestoreFestivalFund(w,
          festivalId: festivalId, fundId: fundId, restoredBy: restoredBy, restoredByUsername: restoredByUsername));
}
