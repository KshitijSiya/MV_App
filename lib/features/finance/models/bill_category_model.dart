import 'package:cloud_firestore/cloud_firestore.dart';

class BillCategory {
  final String id;
  final String name;
  final int year;
  final bool isDeleted;
  final String createdBy; // Admin UID who created this category
  final DateTime createdAt; // When category was created

  BillCategory({
    required this.id,
    required this.name,
    required this.year,
    this.isDeleted = false,
    required this.createdBy,
    required this.createdAt,
  });

  // Factory constructor to create a BillCategory from a Firestore document
  factory BillCategory.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BillCategory(
      id: doc.id,
      name: data['name'] ?? '',
      year: data['year'] ?? 0,
      isDeleted: data['isDeleted'] ?? false,
      createdBy: data['createdBy'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(), // Fallback for old categories
    );
  }
  
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'year': year,
      'isDeleted': isDeleted,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
