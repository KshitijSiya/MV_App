import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mv_app/features/finance/models/expense_item_model.dart';

class FinanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // --- Shopping List Methods ---

  // Get a stream of shopping list items
  Stream<QuerySnapshot> getShoppingListStream() {
    return _firestore.collection('shopping_list').orderBy('name').snapshots();
  }

  // Add a new item to the shopping list
  Future<void> addShoppingListItem(String itemName) {
    return _firestore.collection('shopping_list').add({
      'name': itemName,
      'isChecked': false,
    });
  }

  // Update the checked status of an item
  Future<void> toggleShoppingListItem(String docId, bool isChecked) {
    return _firestore
        .collection('shopping_list')
        .doc(docId)
        .update({'isChecked': isChecked});
  }

  // Delete an item from the shopping list
  Future<void> deleteShoppingListItem(String docId) {
    return _firestore.collection('shopping_list').doc(docId).delete();
  }

  // (Inside your FinanceService class)

  // --- Bill/Expense Methods ---
  // Get a stream of bills, ordered by creation date
  Stream<QuerySnapshot> getBillsStream() {
    return _firestore
        .collection('bills')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }
  
  Future<void> addBill({
    required String vendorName,
    required DateTime receiptDate,
    required List<ExpenseItem> items,
    // For now, we will hardcode the category. We will add the UI for this later.
    required String category, 
  }) async {
    // Get current user info
    final User? currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      throw Exception("No user logged in");
    }
    final userDoc = await _firestore.collection('users').doc(currentUser.uid).get();
    final username = userDoc.data()?['username'] ?? 'Unknown User';

    // Calculate total amount
    final double totalAmount = items.fold(0.0, (total, item) => total + item.cost);

    // Convert the list of ExpenseItem objects to a list of Maps for Firestore
    final List<Map<String, dynamic>> itemsAsMaps = items
        .map((item) => {'name': item.name, 'cost': item.cost})
        .toList();

    // Create a new bill document in the 'bills' collection
    await _firestore.collection('bills').add({
      'vendorName': vendorName,
      'receiptDate': Timestamp.fromDate(receiptDate),
      'createdAt': FieldValue.serverTimestamp(), // Automatic timestamp
      'items': itemsAsMaps,
      'totalAmount': totalAmount,
      'category': category,
      'subcategory': null, // We will add this feature later
      'addedByUserId': currentUser.uid,
      'addedByUsername': username,
      'receiptImageUrl': null, // We will add image upload later
    });
  }
}