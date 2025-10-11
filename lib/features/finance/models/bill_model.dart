import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/finance/models/expense_item_model.dart';

class Bill {
  final String id;
  final String vendorName;
  final Timestamp receiptDate; // Renamed from 'date'
  final Timestamp createdAt;   // New field for auto-timestamp
  final List<ExpenseItem> items;
  final double totalAmount;
  final String category;
  final String? subcategory;
  final String addedByUserId;
  final String addedByUsername;
  final String? receiptImageUrl;

  Bill({
    required this.id,
    required this.vendorName,
    required this.receiptDate,
    required this.createdAt,
    required this.items,
    required this.totalAmount,
    required this.category,
    this.subcategory,
    required this.addedByUserId,
    required this.addedByUsername,
    this.receiptImageUrl,
  });
}