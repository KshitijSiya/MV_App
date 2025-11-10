// lib/features/finance/models/fund_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class FundModel {
  final String id;
  final String receivedFrom;
  final double amount;
  final DateTime dateReceived;
  final String createdBy;
  final int year;

  FundModel({
    required this.id,
    required this.receivedFrom,
    required this.amount,
    required this.dateReceived,
    required this.createdBy,
    required this.year,
  });

  // Convert a FundModel into a Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'receivedFrom': receivedFrom,
      'amount': amount,
      'dateReceived': Timestamp.fromDate(dateReceived),
      'createdBy': createdBy,
      'year': year,
    };
  }

  // Create a FundModel from a Firestore document
  factory FundModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FundModel(
      id: doc.id,
      receivedFrom: data['receivedFrom'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      dateReceived: (data['dateReceived'] as Timestamp).toDate(),
      createdBy: data['createdBy'] ?? '',
      year: data['year'] ?? DateTime.now().year,
    );
  }
}