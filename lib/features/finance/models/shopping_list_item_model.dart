import 'package:cloud_firestore/cloud_firestore.dart';

class ShoppingListItem {
  final String id;
  final String name;
  final bool isPurchased;

  ShoppingListItem({
    required this.id,
    required this.name,
    required this.isPurchased,
  });

  // Convert a ShoppingListItem object into a map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'isPurchased': isPurchased,
    };
  }

  // Create a ShoppingListItem object from a Firestore document
  factory ShoppingListItem.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return ShoppingListItem(
      id: doc.id,
      name: data['name'] ?? '',
      isPurchased: data['isPurchased'] ?? false,
    );
  }
}
