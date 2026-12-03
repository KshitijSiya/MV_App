// lib/features/finance/models/log_entry_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/core/utils/firestore_time.dart';

/// One audit-log entry: who did which action, and when (D10, CONVENTIONS §4).
/// Stored at `<receipt|collection|festival>/logs/{id}`.
class LogEntryModel {
  final String id;
  final String action; // created, edited, deleted, restored, reimbursement_settled, locked, unlocked
  final String changedBy; // uid
  final String changedByUsername;
  final DateTime timestamp;
  final String? reason; // lock/unlock reason (T10)

  const LogEntryModel({
    required this.id,
    required this.action,
    required this.changedBy,
    required this.changedByUsername,
    required this.timestamp,
    this.reason,
  });

  factory LogEntryModel.fromFirestore(DocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    return LogEntryModel(
      id: doc.id,
      action: data['action'] ?? '',
      changedBy: data['changedBy'] ?? '',
      changedByUsername: data['changedByUsername'] ?? 'Unknown',
      timestamp: readTime(data['timestamp']),
      reason: data['reason'],
    );
  }

  /// Label shown in the log screen.
  String get label {
    switch (action) {
      case 'created':
        return 'Added';
      case 'edited':
        return 'Edited';
      case 'deleted':
        return 'Deleted';
      case 'restored':
        return 'Restored';
      case 'reimbursement_settled':
        return 'Marked as paid';
      case 'locked':
        return 'Locked';
      case 'unlocked':
        return 'Unlocked';
      default:
        return action.isEmpty ? 'Changed' : action[0].toUpperCase() + action.substring(1);
    }
  }

  Color get color {
    switch (action) {
      case 'created':
        return Colors.green;
      case 'edited':
        return Colors.blue;
      case 'deleted':
        return Colors.red;
      case 'restored':
        return Colors.orange;
      case 'reimbursement_settled':
        return Colors.teal;
      case 'locked':
      case 'unlocked':
        return Colors.deepPurple;
      default:
        return Colors.grey;
    }
  }
}
