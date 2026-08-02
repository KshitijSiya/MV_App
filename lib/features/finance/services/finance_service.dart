import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/shopping_list_item_model.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';
import 'package:mv_app/features/finance/models/bill_log_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';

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
      // Sort in memory instead (descending by startDate)
      festivals.sort((a, b) => b.startDate.compareTo(a.startDate));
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
    );
    await docRef.set(festival.toMap());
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
}