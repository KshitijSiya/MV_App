import 'package:cloud_firestore/cloud_firestore.dart';

class BillModel {
  final String id;
  final String title;
  final double totalAmount;
  final DateTime receiptDate;
  final String description;
  final String createdBy;
  final String? imageUrl; // Can be null if no image is uploaded
  final bool isDeleted;
  final int year;
  final String? receiptUrl;
  final String? storagePath;

  BillModel({
    required this.id,
    required this.title,
    required this.totalAmount,
    required this.receiptDate,
    this.description = '',
    required this.createdBy,
    this.imageUrl,
    this.isDeleted = false,
    required this.year,
    this.receiptUrl,
    this.storagePath,
  });

  // Convert a BillModel into a Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'totalAmount': totalAmount,
      'receiptDate': Timestamp.fromDate(receiptDate),
      'description': description,
      'createdBy': createdBy,
      'imageUrl': imageUrl,
      'isDeleted': isDeleted,
      'year': year,
      'receiptUrl': receiptUrl,
      'storagePath': storagePath,
    };
  }

  // Create a BillModel from a Firestore document
  factory BillModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BillModel(
      id: doc.id,
      title: data['title'] ?? '',
      totalAmount: (data['totalAmount'] ?? 0).toDouble(),
      receiptDate: (data['receiptDate'] as Timestamp).toDate(),
      description: data['description'] ?? '',
      createdBy: data['createdBy'] ?? '',
      imageUrl: data['imageUrl'],
      isDeleted: data['isDeleted'] ?? false,
      year: data['year'] ?? (data['receiptDate'] as Timestamp).toDate().year,
      receiptUrl: data['receiptUrl'],
      storagePath: data['storagePath'],
    );
  }
}
