import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/shopping_list_item_model.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';

class FinanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Bill Methods
  Future<void> addBill({
    required int year,
    required String categoryId,
    required BillModel bill,
  }) async {
    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .doc(bill.id)
        .set(bill.toMap());
  }

  Stream<List<BillModel>> getBillsStream({
    required int year,
    required String categoryId,
  }) {
    return _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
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
  }) async {
    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .doc(billId)
        .update({'isDeleted': true});
  }
  Future<void> updateBill({
    required String categoryId,
    required BillModel bill,
  }) async {
    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .doc(bill.id)
        .update(bill.toMap());
  }
  // --- Fund Methods ---

  Future<void> addFund({required FundModel fund}) async {
    await _firestore
        .collection('funds')
        .doc(fund.id)
        .set(fund.toMap());
  }

  Stream<List<FundModel>> getFundsStream(int year) {
    return _firestore
        .collection('funds')
        .where('year', isEqualTo: year)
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
        .where('year', isEqualTo: year)
        .where('isDeleted', isEqualTo: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => BillModel.fromFirestore(doc))
          .toList();
    });
  }

  // Bill Category Methods
  Future<void> addBillCategory({
    required int year,
    required String categoryName,
  }) async {
    await _firestore.collection('bill_categories').add({
      'name': categoryName,
      'year': year,
    });
  }

  Stream<List<BillCategory>> getBillCategoriesStream(int year) {
    return _firestore
        .collection('bill_categories')
        .where('year', isEqualTo: year)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        // FIX: Pass the entire DocumentSnapshot 'doc' to the factory
        return BillCategory.fromFirestore(doc);
      }).toList();
    });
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
}