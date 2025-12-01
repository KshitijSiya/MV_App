// lib/features/finance/models/bill_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class BillModel {
  final String id;
  final String title;
  final double totalAmount;
  final DateTime receiptDate;
  final String description;
  final String createdBy;
  final String? receiptUrl; // Cloudinary URL
  final String? storagePath; // Legacy Firebase path (can be null)
  final bool isDeleted;
  final int year;
  
  // --- NEW FIELDS ---
  final String? paidBy; // e.g. "Sanket" (Optional)
  final bool isReimbursement; // true = Pending, false = Paid from Fund

  // Legacy field support (imageUrl) is handled in UI, not strictly needed here 
  // if we migrate fully, but kept for safety in toMap/fromFirestore if you wish.
  final String? imageUrl; 

  BillModel({
    required this.id,
    required this.title,
    required this.totalAmount,
    required this.receiptDate,
    this.description = '',
    required this.createdBy,
    this.receiptUrl,
    this.storagePath,
    this.imageUrl,
    this.isDeleted = false,
    required this.year,
    this.paidBy,
    this.isReimbursement = false, // Default to Paid from Fund
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'totalAmount': totalAmount,
      'receiptDate': Timestamp.fromDate(receiptDate),
      'description': description,
      'createdBy': createdBy,
      'receiptUrl': receiptUrl,
      'storagePath': storagePath,
      'imageUrl': imageUrl,
      'isDeleted': isDeleted,
      'year': year,
      // New Fields
      'paidBy': paidBy,
      'isReimbursement': isReimbursement,
    };
  }

  factory BillModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BillModel(
      id: doc.id,
      title: data['title'] ?? '',
      totalAmount: (data['totalAmount'] ?? 0).toDouble(),
      receiptDate: (data['receiptDate'] as Timestamp).toDate(),
      description: data['description'] ?? '',
      createdBy: data['createdBy'] ?? '',
      receiptUrl: data['receiptUrl'],
      storagePath: data['storagePath'],
      imageUrl: data['imageUrl'],
      isDeleted: data['isDeleted'] ?? false,
      year: data['year'] ?? (data['receiptDate'] as Timestamp).toDate().year,
      // New Fields (Handle nulls for old bills)
      paidBy: data['paidBy'],
      isReimbursement: data['isReimbursement'] ?? false,
    );
  }
}