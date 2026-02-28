// lib/features/finance/models/bill_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class BillModel {
  final String id;
  final String title;
  final int totalAmount; // Changed from double to int (whole rupees only)
  final DateTime receiptDate;
  final String description;
  final String createdBy;
  final String? receiptUrl; // Cloudinary URL
  final String? storagePath; // Legacy Firebase path (can be null)
  final bool isDeleted;
  final int year;
  
  // --- ACCOUNTABILITY FIELDS ---
  final DateTime createdAt; // When bill was first created
  final DateTime updatedAt; // Last edit timestamp
  final String? lastEditedBy; // UID of last editor (null if never edited)
  
  // --- PAYMENT FIELDS ---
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
    // Accountability fields
    required this.createdAt,
    required this.updatedAt,
    this.lastEditedBy,
    // Payment fields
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
      // Accountability fields
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'lastEditedBy': lastEditedBy,
      // Payment fields
      'paidBy': paidBy,
      'isReimbursement': isReimbursement,
    };
  }

  factory BillModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    // Handle legacy double values and convert to int
    final dynamic amountValue = data['totalAmount'] ?? 0;
    final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();
    
    return BillModel(
      id: doc.id,
      title: data['title'] ?? '',
      totalAmount: amount,
      receiptDate: (data['receiptDate'] as Timestamp).toDate(),
      description: data['description'] ?? '',
      createdBy: data['createdBy'] ?? '',
      receiptUrl: data['receiptUrl'],
      storagePath: data['storagePath'],
      imageUrl: data['imageUrl'],
      isDeleted: data['isDeleted'] ?? false,
      year: data['year'] ?? (data['receiptDate'] as Timestamp).toDate().year,
      // Accountability fields (use createdAt fallback for old data)
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : (data['receiptDate'] as Timestamp).toDate(), // Fallback to receiptDate for old bills
      updatedAt: data['updatedAt'] != null
          ? (data['updatedAt'] as Timestamp).toDate()
          : (data['receiptDate'] as Timestamp).toDate(), // Fallback to receiptDate
      lastEditedBy: data['lastEditedBy'],
      // Payment fields (Handle nulls for old bills)
      paidBy: data['paidBy'],
      isReimbursement: data['isReimbursement'] ?? false,
    );
  }
}