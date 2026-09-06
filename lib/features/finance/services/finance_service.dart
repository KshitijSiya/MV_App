import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/shopping_list_item_model.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';
import 'package:mv_app/features/finance/models/bill_log_model.dart';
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
    required DateTime startDate,
    required DateTime endDate,
    required String createdBy,
    String iconName = 'event',
  }) async {
    final docRef = _firestore.collection('festivals').doc();
    final festival = FestivalModel(
      id: docRef.id,
      name: name,
      year: year,
      type: type,
      startDate: startDate,
      endDate: endDate,
      isDeleted: false,
      createdBy: createdBy,
      createdAt: DateTime.now(),
      iconName: iconName,
      isPinned: false,
    );
    await docRef.set(festival.toMap());
  }

  Future<void> updateFestival({
    required String festivalId,
    required String newName,
    String? iconName,
  }) async {
    final Map<String, dynamic> data = {'name': newName};
    if (iconName != null) {
      data['iconName'] = iconName;
    }
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .update(data);
  }

  Future<void> togglePinFestival({
    required String festivalId,
    required bool isPinned,
  }) async {
    final batch = _firestore.batch();
    
    if (isPinned) {
      // Unpin any other currently pinned festivals
      final currentlyPinned = await _firestore
          .collection('festivals')
          .where('isPinned', isEqualTo: true)
          .get();
      for (var doc in currentlyPinned.docs) {
        if (doc.id != festivalId) {
          batch.update(doc.reference, {'isPinned': false});
        }
      }
    }

    final targetRef = _firestore.collection('festivals').doc(festivalId);
    batch.update(targetRef, {'isPinned': isPinned});

    await batch.commit();
  }

  Future<void> deleteFestival({
    required String festivalId,
  }) async {
    final festRef = _firestore.collection('festivals').doc(festivalId);
    final billsSnapshot = await festRef.collection('bills').where('isDeleted', isEqualTo: false).get();
    final fundsSnapshot = await festRef.collection('funds').where('isDeleted', isEqualTo: false).get();

    WriteBatch batch = _firestore.batch();
    batch.update(festRef, {'isDeleted': true});

    for (var doc in billsSnapshot.docs) {
      batch.update(doc.reference, {'isDeleted': true});
    }
    for (var doc in fundsSnapshot.docs) {
      batch.update(doc.reference, {'isDeleted': true});
    }

    await batch.commit();
  }
  // --- End of Festival Methods ---

  // Bill Methods
  // Creates a new bill and returns the Firestore-generated document ID
  Future<String> addBill({
    required int year,
    required String categoryId,
    required BillModel bill,
    required String username, // For log entry
  }) async {
    // Let Firestore generate the ID
    final docRef = _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .doc();
    
    final now = DateTime.now();
    
    // Create bill with Firestore-generated ID and timestamps
    final billWithId = BillModel(
      id: docRef.id, // Use Firestore-generated ID
      title: bill.title,
      totalAmount: bill.totalAmount,
      receiptDate: bill.receiptDate,
      description: bill.description,
      createdBy: bill.createdBy,
      receiptUrl: bill.receiptUrl,
      storagePath: bill.storagePath,
      imageUrl: bill.imageUrl,
      isDeleted: false,
      year: year,
      createdAt: now,
      updatedAt: now,
      lastEditedBy: null, // Not edited yet
      paidBy: bill.paidBy,
      isReimbursement: bill.isReimbursement,
    );
    
    // Save to Firestore
    await docRef.set(billWithId.toMap());
    
    // Create audit log
    await _createBillLog(
      billId: docRef.id,
      categoryId: categoryId,
      action: 'created',
      changedBy: bill.createdBy,
      changedByUsername: username,
    );
    
    return docRef.id; // Return the generated ID
  }

  Stream<List<BillModel>> getBillsStream({
    required int year,
    required String categoryId,
  }) {
    return _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        .orderBy('receiptDate', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        // FIX: Pass the entire DocumentSnapshot 'doc' to the factory
        return BillModel.fromFirestore(doc);
      }).toList();
    });
  }
  Future<void> deleteBill({
    required String categoryId,
    required String billId,
    required String deletedBy, // Admin UID
    required String deletedByUsername, // For log
  }) async {
    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .doc(billId)
        .update({'isDeleted': true});
    
    // Create audit log
    await _createBillLog(
      billId: billId,
      categoryId: categoryId,
      action: 'deleted',
      changedBy: deletedBy,
      changedByUsername: deletedByUsername,
    );
  }
  Future<void> updateBill({
    required String categoryId,
    required BillModel bill,
    required String editedBy, // UID of editor
    required String editedByUsername, // For log
  }) async {
    // Update with new timestamp and editor tracking
    final updatedBill = BillModel(
      id: bill.id,
      title: bill.title,
      totalAmount: bill.totalAmount,
      receiptDate: bill.receiptDate,
      description: bill.description,
      createdBy: bill.createdBy,
      receiptUrl: bill.receiptUrl,
      storagePath: bill.storagePath,
      imageUrl: bill.imageUrl,
      isDeleted: bill.isDeleted,
      year: bill.year,
      createdAt: bill.createdAt, // Keep original
      updatedAt: DateTime.now(), // Update timestamp
      lastEditedBy: editedBy, // Track who edited
      paidBy: bill.paidBy,
      isReimbursement: bill.isReimbursement,
    );
    
    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .doc(bill.id)
        .update(updatedBill.toMap());
    
    // Create audit log
    await _createBillLog(
      billId: bill.id,
      categoryId: categoryId,
      action: 'edited',
      changedBy: editedBy,
      changedByUsername: editedByUsername,
    );
  }
  // --- Fund Methods ---

  // Creates a new fund entry and returns the Firestore-generated document ID
  Future<String> addFund({
    required FundModel fund,
  }) async {
    // Let Firestore generate the ID
    final docRef = _firestore.collection('funds').doc();
    
    final now = DateTime.now();
    
    // Create fund with Firestore-generated ID and timestamps
    final fundWithId = FundModel(
      id: docRef.id,
      amount: fund.amount,
      dateReceived: fund.dateReceived,
      year: fund.year,
      createdBy: fund.createdBy,
      isDeleted: false,
      createdAt: now,
      updatedAt: now,
      lastEditedBy: null,
      receivedFrom: fund.receivedFrom,
      handledBy: fund.handledBy,
      category: fund.category,
    );
    
    await docRef.set(fundWithId.toMap());
    
    return docRef.id;
  }

  Future<void> deleteFund(String fundId) async {
    await _firestore
        .collection('funds')
        .doc(fundId)
        .update({'isDeleted': true});
  }

  Stream<List<FundModel>> getFundsStream(int year) {
    return _firestore
        .collection('funds')
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        .orderBy('dateReceived', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return FundModel.fromFirestore(doc);
      }).toList();
    });
  }
  // --- End of Fund Methods ---
  
  Stream<List<BillModel>> getAllBillsStream(int year) {
    return _firestore
        .collectionGroup('bills')
        // Removed where filters to avoid requiring a composite index in Firebase Console
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .where((doc) => doc.reference.path.startsWith('festivals/'))
          .map((doc) => BillModel.fromFirestore(doc))
          .where((bill) => bill.year == year && !bill.isDeleted)
          .toList();
    });
  }

  Stream<List<FestivalFundModel>> getAllFestivalFundsStream(int year) {
    return _firestore
        .collectionGroup('funds')
        // Removed where filters to avoid requiring a composite index in Firebase Console
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .where((doc) => doc.reference.path.startsWith('festivals/'))
          .map((doc) => FestivalFundModel.fromFirestore(doc))
          .where((fund) => fund.year == year && !fund.isDeleted)
          .toList();
    });
  }

  // Bill Category Methods
  Future<void> addBillCategory({
    required int year,
    required String categoryName,
    required String createdBy, // Admin UID
  }) async {
    await _firestore.collection('bill_categories').add({
      'name': categoryName,
      'year': year,
      'isDeleted': false,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  Stream<List<BillCategory>> getBillCategoriesStream(int year) {
    return _firestore
        .collection('bill_categories')
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        // FIX: Pass the entire DocumentSnapshot 'doc' to the factory
        return BillCategory.fromFirestore(doc);
      }).toList();
    });
  }

  Future<void> updateBillCategory({
    required String categoryId,
    required String newName,
  }) async {
    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .update({'name': newName});
  }

  Future<void> deleteBillCategory(String categoryId) async {
    // 1. Get a reference to the category doc
    final categoryRef =
        _firestore.collection('bill_categories').doc(categoryId);

    // 2. Get a reference to all bills inside that category
    final billsSnapshot =
        await categoryRef.collection('bills').where('isDeleted', isEqualTo: false).get();

    // 3. Create a new batch write
    WriteBatch batch = _firestore.batch();

    // 4. Mark the category itself as deleted
    batch.update(categoryRef, {'isDeleted': true});

    // 5. Loop through all bills and mark them as deleted too
    for (var doc in billsSnapshot.docs) {
      batch.update(doc.reference, {'isDeleted': true});
    }

    // 6. Commit all changes at once (atomically)
    await batch.commit();
  }

  // Shopping List Methods
  Future<void> addShoppingListItem({
    required int year,
    required String categoryId,
    required String itemName,
  }) async {
    final newItem = ShoppingListItem(
      id: '', // Firestore will generate this
      name: itemName,
      isPurchased: false,
    );
    await _firestore
        .collection('shopping_list_categories')
        .doc(categoryId)
        .collection('items')
        .add(newItem.toMap());
  }

  Stream<List<ShoppingListItem>> getShoppingListItemsStream({
    required int year,
    required String categoryId,
  }) {
     return _firestore
        .collection('shopping_list_categories')
        .doc(categoryId)
        .collection('items')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        // FIX: Pass the entire DocumentSnapshot 'doc' to the factory
        return ShoppingListItem.fromFirestore(doc);
      }).toList();
    });
  }

  Future<void> deleteShoppingListItem({
    required int year,
    required String categoryId,
    required String itemId,
  }) async {
    await _firestore
        .collection('shopping_list_categories')
        .doc(categoryId)
        .collection('items')
        .doc(itemId)
        .delete();
  }

  // Shopping List Category Methods
   Future<void> addShoppingListCategory({
    required int year,
    required String categoryName,
  }) async {
    await _firestore.collection('shopping_list_categories').add({
      'name': categoryName,
      'year': year,
    });
  }

  Stream<List<BillCategory>> getShoppingListCategoriesStream(int year) {
    return _firestore
        .collection('shopping_list_categories')
        .where('year', isEqualTo: year)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        // FIX: Pass the entire DocumentSnapshot 'doc' to the factory
        return BillCategory.fromFirestore(doc);
      }).toList();
    });
  }

  // --- Bill Log Methods (Audit Trail) ---
  
  // Internal method to create bill log entries
  Future<void> _createBillLog({
    required String billId,
    required String categoryId,
    required String action, // 'created', 'edited', 'deleted'
    required String changedBy,
    required String changedByUsername,
  }) async {
    final log = BillLogModel(
      id: '', // Firestore will generate
      billId: billId,
      categoryId: categoryId,
      action: action,
      changedBy: changedBy,
      changedByUsername: changedByUsername,
      timestamp: DateTime.now(),
    );
    
    await _firestore.collection('bill_logs').add(log.toMap());
  }
  
  // Get logs for a specific bill (for the 3-dot menu "View Log" screen)
  Stream<List<BillLogModel>> getBillLogsStream({
    required String billId,
  }) {
    // Note: Removed orderBy to avoid requiring composite Firestore index
    // Sorting is done in-memory after fetching
    return _firestore
        .collection('bill_logs')
        .where('billId', isEqualTo: billId)
        .snapshots()
        .map((snapshot) {
      final logs = snapshot.docs
          .map((doc) => BillLogModel.fromFirestore(doc))
          .toList();
      // Sort by timestamp (oldest first)
      logs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return logs;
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

  Stream<List<FestivalModel>> getSameNamedFestivalsStream(String name) {
    final lowerName = name.toLowerCase();
    return _firestore
        .collection('festivals')
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => FestivalModel.fromFirestore(doc))
          .where((f) => f.name.toLowerCase() == lowerName)
          .toList();
    });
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

  Future<String> addFestivalBill({
    required String festivalId,
    required FestivalBillModel bill,
    required String username,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc();

    final now = DateTime.now();
    final billWithId = FestivalBillModel(
      id: docRef.id,
      festivalId: festivalId,
      title: bill.title,
      totalAmount: bill.totalAmount,
      receiptDate: bill.receiptDate,
      description: bill.description,
      createdBy: bill.createdBy,
      receiptUrl: bill.receiptUrl,
      storagePath: bill.storagePath,
      imageUrl: bill.imageUrl,
      isDeleted: false,
      year: bill.year,
      createdAt: now,
      updatedAt: now,
      lastEditedBy: null,
      paidBy: bill.paidBy,
      isReimbursement: bill.isReimbursement,
    );

    await docRef.set(billWithId.toMap());

    // Create Audit Log nested under this specific bill: festivals/{id}/bills/{billId}/logs/{logId}
    await docRef.collection('logs').add({
      'action': 'created',
      'changedBy': bill.createdBy,
      'changedByUsername': username,
      'timestamp': Timestamp.fromDate(now),
    });

    return docRef.id;
  }

  Future<void> updateFestivalBill({
    required String festivalId,
    required FestivalBillModel bill,
    required String editedBy,
    required String editedByUsername,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(bill.id);

    final now = DateTime.now();
    final updatedBill = FestivalBillModel(
      id: bill.id,
      festivalId: festivalId,
      title: bill.title,
      totalAmount: bill.totalAmount,
      receiptDate: bill.receiptDate,
      description: bill.description,
      createdBy: bill.createdBy,
      receiptUrl: bill.receiptUrl,
      storagePath: bill.storagePath,
      imageUrl: bill.imageUrl,
      isDeleted: bill.isDeleted,
      year: bill.year,
      createdAt: bill.createdAt,
      updatedAt: now,
      lastEditedBy: editedBy,
      paidBy: bill.paidBy,
      isReimbursement: bill.isReimbursement,
    );

    await docRef.update(updatedBill.toMap());

    // Create Audit Log nested under this specific bill
    await docRef.collection('logs').add({
      'action': 'edited',
      'changedBy': editedBy,
      'changedByUsername': editedByUsername,
      'timestamp': Timestamp.fromDate(now),
    });
  }

  Future<void> deleteFestivalBill({
    required String festivalId,
    required String billId,
    required String deletedBy,
    required String deletedByUsername,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(billId);

    final now = DateTime.now();
    await docRef.update({
      'isDeleted': true,
      'deletedBy': deletedByUsername,
      'deletedAt': Timestamp.fromDate(now),
    });

    // Create Audit Log nested under this specific bill
    await docRef.collection('logs').add({
      'action': 'deleted',
      'changedBy': deletedBy,
      'changedByUsername': deletedByUsername,
      'timestamp': Timestamp.fromDate(now),
    });
  }

  /// Mark a festival bill's reimbursement as settled / paid from fund
  Future<void> markFestivalBillReimbursed({
    required String festivalId,
    required String billId,
    required String settledBy,
    required String settledByUsername,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(billId);

    final now = DateTime.now();
    await docRef.update({
      'isReimbursement': false,
      'updatedAt': Timestamp.fromDate(now),
      'lastEditedBy': settledBy,
    });

    // Create Audit Log entry under this specific bill
    await docRef.collection('logs').add({
      'action': 'reimbursement_settled',
      'changedBy': settledBy,
      'changedByUsername': settledByUsername,
      'timestamp': Timestamp.fromDate(now),
    });
  }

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
  Future<void> restoreFestivalBill({
    required String festivalId,
    required String billId,
    required String restoredBy,
    required String restoredByUsername,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(billId);

    final now = DateTime.now();
    await docRef.update({
      'isDeleted': false,
      'deletedBy': null,
      'deletedAt': null,
      'updatedAt': Timestamp.fromDate(now),
      'lastEditedBy': restoredByUsername,
    });

    await docRef.collection('logs').add({
      'action': 'restored',
      'changedBy': restoredBy,
      'changedByUsername': restoredByUsername,
      'timestamp': Timestamp.fromDate(now),
    });
  }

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

    await docRef.delete();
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

  Stream<List<BillLogModel>> getFestivalBillLogsStream({
    required String festivalId,
    required String billId,
  }) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('bills')
        .doc(billId)
        .collection('logs')
        .snapshots()
        .map((snapshot) {
      final logs = snapshot.docs.map((doc) {
        final data = doc.data();
        return BillLogModel(
          id: doc.id,
          billId: billId,
          categoryId: festivalId,
          action: data['action'] ?? '',
          changedBy: data['changedBy'] ?? '',
          changedByUsername: data['changedByUsername'] ?? '',
          timestamp: data['timestamp'] != null
              ? (data['timestamp'] as Timestamp).toDate()
              : DateTime.now(),
        );
      }).toList();
      logs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return logs;
    });
  }

  Future<String> addFestivalFund({
    required String festivalId,
    required FestivalFundModel fund,
    required String username,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('funds')
        .doc();

    final now = DateTime.now();
    final fundWithId = FestivalFundModel(
      id: docRef.id,
      festivalId: festivalId,
      amount: fund.amount,
      dateReceived: fund.dateReceived,
      year: fund.year,
      createdBy: fund.createdBy,
      isDeleted: false,
      createdAt: now,
      updatedAt: now,
      lastEditedBy: null,
      receivedFrom: fund.receivedFrom,
      handledBy: fund.handledBy,
    );

    await docRef.set(fundWithId.toMap());

    return docRef.id;
  }

  Future<void> updateFestivalFund({
    required String festivalId,
    required FestivalFundModel fund,
    required String editedBy,
    required String editedByUsername,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('funds')
        .doc(fund.id);

    final now = DateTime.now();
    final updatedFund = FestivalFundModel(
      id: fund.id,
      festivalId: festivalId,
      amount: fund.amount,
      dateReceived: fund.dateReceived,
      year: fund.year,
      createdBy: fund.createdBy,
      isDeleted: fund.isDeleted,
      createdAt: fund.createdAt,
      updatedAt: now,
      lastEditedBy: editedBy,
      receivedFrom: fund.receivedFrom,
      handledBy: fund.handledBy,
    );

    await docRef.update(updatedFund.toMap());
  }

  Future<void> deleteFestivalFund({
    required String festivalId,
    required String fundId,
    required String deletedBy,
    required String deletedByUsername,
  }) async {
    final docRef = _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('funds')
        .doc(fundId);

    await docRef.update({'isDeleted': true});

    // Create Audit Log nested under this specific fund
    await docRef.collection('logs').add({
      'action': 'deleted',
      'changedBy': deletedBy,
      'changedByUsername': deletedByUsername,
      'timestamp': Timestamp.fromDate(DateTime.now()),
    });
  }
}