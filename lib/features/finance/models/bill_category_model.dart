import 'package:cloud_firestore/cloud_firestore.dart';

class BillCategory {
  final String id;
  final String name;
  final int year;
  final bool isDeleted;

  BillCategory({
    required this.id,
    required this.name,
    required this.year,
    this.isDeleted = false,
  });

  // Factory constructor to create a BillCategory from a Firestore document
  factory BillCategory.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BillCategory(
      id: doc.id,
      name: data['name'] ?? '',
      year: data['year'] ?? 0,
      isDeleted: data['isDeleted'] ?? false,
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'year': year,
      'isDeleted': isDeleted,
    };
  }
}
