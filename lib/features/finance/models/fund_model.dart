// lib/features/finance/models/fund_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class FundModel {
  final String id;
  final double amount;
  final DateTime dateReceived;
  final int year;
  final String createdBy;
  final bool isDeleted;
  
  // --- NEW FIELDS ---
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
      // New Fields
      'receivedFrom': receivedFrom,
      'handledBy': handledBy,
      'category': category,
    };
  }

  factory FundModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FundModel(
      id: doc.id,
      amount: (data['amount'] ?? 0).toDouble(),
      dateReceived: (data['dateReceived'] as Timestamp).toDate(),
      year: data['year'] ?? DateTime.now().year,
      createdBy: data['createdBy'] ?? '',
      isDeleted: data['isDeleted'] ?? false,
      // Handle potential nulls for existing data
      receivedFrom: data['receivedFrom'] ?? 'Unknown', 
      handledBy: data['handledBy'] ?? 'Unknown',
      category: data['category'],
    );
  }
}