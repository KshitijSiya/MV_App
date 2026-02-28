// lib/features/finance/models/bill_log_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class BillLogModel {
  final String id;
  final String billId; // Which bill this log entry is for
  final String categoryId; // Which category the bill belongs to
  final String action; // 'created', 'edited', 'deleted'
  final String changedBy; // UID of the user who performed the action
  final String changedByUsername; // Username for easy display (avoid extra lookups)
  final DateTime timestamp;

  BillLogModel({
    required this.id,
    required this.billId,
    required this.categoryId,
    required this.action,
    required this.changedBy,
    required this.changedByUsername,
    required this.timestamp,
  });

  // Convert to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'billId': billId,
      'categoryId': categoryId,
      'action': action,
      'changedBy': changedBy,
      'changedByUsername': changedByUsername,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }

  // Create from Firestore document
  factory BillLogModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BillLogModel(
      id: doc.id,
      billId: data['billId'] ?? '',
      categoryId: data['categoryId'] ?? '',
      action: data['action'] ?? '',
      changedBy: data['changedBy'] ?? '',
      changedByUsername: data['changedByUsername'] ?? 'Unknown',
      timestamp: (data['timestamp'] as Timestamp).toDate(),
    );
  }
}
