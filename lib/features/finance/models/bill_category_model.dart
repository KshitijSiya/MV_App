import 'package:cloud_firestore/cloud_firestore.dart';

class BillCategory {
  final String id;
  final String name;

  BillCategory({
    required this.id,
    required this.name,
  });

  // Factory constructor to create a BillCategory from a Firestore document
  factory BillCategory.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BillCategory(
      id: doc.id,
      name: data['name'] ?? '',
    );
  }
}
