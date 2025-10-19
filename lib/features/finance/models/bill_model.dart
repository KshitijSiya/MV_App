import 'package:cloud_firestore/cloud_firestore.dart';

class Bill {
  final String id;
  final String title;
  final String? description;
  final double totalAmount;
  final Timestamp receiptDate;
  final Timestamp createdAt;
  final String addedByUserId;
  final String addedByUsername;
  final String? receiptImageUrl;

  Bill({
    required this.id,
    required this.title,
    this.description,
    required this.totalAmount,
    required this.receiptDate,
    required this.createdAt,
    required this.addedByUserId,
    required this.addedByUsername,
    this.receiptImageUrl,
  });
}

