// lib/features/finance/models/fund_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class FundModel {
  final String id;
  final int amount; // Changed from double to int (whole rupees only)
  final DateTime dateReceived;
  final int year;
  final String createdBy;
  final bool isDeleted;
  
  // --- ACCOUNTABILITY FIELDS ---
  final DateTime createdAt; // When fund entry was first created
  final DateTime updatedAt; // Last edit timestamp
  final String? lastEditedBy; // UID of last editor (null if never edited)
  
  // --- FUND DETAILS ---
  final String receivedFrom; // Who gave the money?
  final String handledBy;    // Who took the cash?
  final String? category;    // (Optional) E.g., "Holi", "General"

  FundModel({
    required this.id,
    required this.amount,
    required this.dateReceived,
    required this.year,
    required this.createdBy,
    this.isDeleted = false,
    // Accountability fields
    required this.createdAt,
    required this.updatedAt,
    this.lastEditedBy,
    // Fund details
    required this.receivedFrom,
    required this.handledBy,
    this.category,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'amount': amount,
      'dateReceived': Timestamp.fromDate(dateReceived),
      'year': year,
      'createdBy': createdBy,
      'isDeleted': isDeleted,
      // Accountability fields
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'lastEditedBy': lastEditedBy,
      // Fund details
      'receivedFrom': receivedFrom,
      'handledBy': handledBy,
      'category': category,
    };
  }

  factory FundModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    // Handle legacy double values and convert to int
    final dynamic amountValue = data['amount'] ?? 0;
    final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();
    
    return FundModel(
      id: doc.id,
      amount: amount,
      dateReceived: (data['dateReceived'] as Timestamp).toDate(),
      year: data['year'] ?? DateTime.now().year,
      createdBy: data['createdBy'] ?? '',
      isDeleted: data['isDeleted'] ?? false,
      // Accountability fields (use dateReceived as fallback for old data)
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : (data['dateReceived'] as Timestamp).toDate(),
      updatedAt: data['updatedAt'] != null
          ? (data['updatedAt'] as Timestamp).toDate()
          : (data['dateReceived'] as Timestamp).toDate(),
      lastEditedBy: data['lastEditedBy'],
      // Fund details (Handle potential nulls for existing data)
      receivedFrom: data['receivedFrom'] ?? 'Unknown', 
      handledBy: data['handledBy'] ?? 'Unknown',
      category: data['category'],
    );
  }
}