import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FinanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // --- Bill Category Methods ---
  Stream<QuerySnapshot> getBillCategoriesStream(int year) {
    return _firestore
        .collection('bill_categories')
        .where('year', isEqualTo: year)
        .orderBy('name')
        .snapshots();
  }

  Future<void> addBillCategory(String categoryName, int year) {
    return _firestore.collection('bill_categories').add({
      'name': categoryName,
      'year': year,
    });
  }

  // --- Bill Methods ---
  Stream<QuerySnapshot> getBillsStream(String categoryId) {
    return _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Future<void> addBill({
    required String categoryId,
    required String title,
    required double totalAmount,
    required DateTime receiptDate,
    String? description,
  }) async {
    final User? currentUser = _auth.currentUser;
    if (currentUser == null) throw Exception("No user logged in");

    final userDoc = await _firestore.collection('users').doc(currentUser.uid).get();
    final username = userDoc.data()?['username'] ?? 'Unknown User';

    await _firestore
        .collection('bill_categories')
        .doc(categoryId)
        .collection('bills')
        .add({
      'title': title,
      'description': description,
      'totalAmount': totalAmount,
      'receiptDate': Timestamp.fromDate(receiptDate),
      'createdAt': FieldValue.serverTimestamp(),
      'addedByUserId': currentUser.uid,
      'addedByUsername': username,
      'receiptImageUrl': null,
    });
  }

  // --- Shopping List Category Methods ---
  Stream<QuerySnapshot> getShoppingListCategoriesStream(int year) {
    return _firestore
        .collection('shopping_list_categories')
        .where('year', isEqualTo: year)
        .orderBy('name')
        .snapshots();
  }

  Future<void> addShoppingListCategory(String categoryName, int year) {
    return _firestore.collection('shopping_list_categories').add({
      'name': categoryName,
      'year': year,
    });
  }

  // --- Shopping List Item Methods ---
  Stream<QuerySnapshot> getShoppingListItemsStream(String categoryId) {
    return _firestore
        .collection('shopping_list_categories')
        .doc(categoryId)
        .collection('items')
        .orderBy('name')
        .snapshots();
  }

  Future<void> addShoppingListItem(String categoryId, String itemName) {
    return _firestore
        .collection('shopping_list_categories')
        .doc(categoryId)
        .collection('items')
        .add({'name': itemName});
  }

  Future<void> deleteShoppingListItem(String categoryId, String itemId) {
    return _firestore
        .collection('shopping_list_categories')
        .doc(categoryId)
        .collection('items')
        .doc(itemId)
        .delete();
  }
}
