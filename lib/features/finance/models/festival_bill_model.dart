import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/utils/firestore_time.dart';

class FestivalBillModel {
  final String id;
  final String festivalId;
  final String title;
  final int totalAmount; // Whole rupees
  final DateTime receiptDate;
  final String description;
  final String createdBy;
  final String? receiptUrl; // Cloudinary URL
  final String? storagePath; // Legacy Firebase path (can be null)
  final bool isDeleted;
  final int year;
  
  // Accountability fields
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? lastEditedBy;
  
  // Payment fields
  final String? paidBy;
  final bool isReimbursement; // true = Pending, false = Paid from Fund

  final String? imageUrl; 

  final String? deletedBy;
  final DateTime? deletedAt;

  /// Why it is in Trash (T09, D22): 'individual' or 'festival'
  /// (see DeleteReason). Null for old items until the Admin's app
  /// backfills it.
  final String? deleteReason;

  FestivalBillModel({
    required this.id,
    required this.festivalId,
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
    required this.createdAt,
    required this.updatedAt,
    this.lastEditedBy,
    this.paidBy,
    this.isReimbursement = false,
    this.deletedBy,
    this.deletedAt,
    this.deleteReason,
  });

  /// Fields for a new receipt. Times come from the server (CONVENTIONS §6).
  Map<String, dynamic> toCreateMap({required String id, required String festivalId}) {
    return {
      'id': id,
      'festivalId': festivalId,
      'title': title,
      'totalAmount': totalAmount,
      'receiptDate': Timestamp.fromDate(receiptDate),
      'description': description,
      'createdBy': createdBy,
      'receiptUrl': receiptUrl,
      'storagePath': storagePath,
      'imageUrl': imageUrl,
      'isDeleted': false,
      'year': year,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastEditedBy': null,
      'paidBy': paidBy,
      'isReimbursement': isReimbursement,
      'deletedBy': null,
      'deletedAt': null,
    };
  }

  /// Only the fields an edit may change. Never rewrites createdAt/createdBy.
  Map<String, dynamic> toUpdateMap({required String editedBy}) {
    return {
      'title': title,
      'totalAmount': totalAmount,
      'receiptDate': Timestamp.fromDate(receiptDate),
      'description': description,
      'receiptUrl': receiptUrl,
      'storagePath': storagePath,
      'paidBy': paidBy,
      'isReimbursement': isReimbursement,
      'updatedAt': FieldValue.serverTimestamp(),
      'lastEditedBy': editedBy,
    };
  }

  factory FestivalBillModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    final dynamic amountValue = data['totalAmount'] ?? 0;
    final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();
    final receiptDate = readTime(data['receiptDate']);
    // Missing (old data) → receipt date; present but pending (just written) → now.
    DateTime timeOr(String key) => data.containsKey(key) ? readTime(data[key]) : receiptDate;

    return FestivalBillModel(
      id: doc.id,
      festivalId: data['festivalId'] ?? '',
      title: data['title'] ?? '',
      totalAmount: amount,
      receiptDate: receiptDate,
      description: data['description'] ?? '',
      createdBy: data['createdBy'] ?? '',
      receiptUrl: data['receiptUrl'],
      storagePath: data['storagePath'],
      imageUrl: data['imageUrl'],
      isDeleted: data['isDeleted'] ?? false,
      year: data['year'] ?? receiptDate.year,
      createdAt: timeOr('createdAt'),
      updatedAt: timeOr('updatedAt'),
      lastEditedBy: data['lastEditedBy'],
      paidBy: data['paidBy'],
      isReimbursement: data['isReimbursement'] ?? false,
      deletedBy: data['deletedBy'],
      deletedAt: readTimeOrNull(data['deletedAt']),
      deleteReason: data['deleteReason'] as String?,
    );
  }
}
