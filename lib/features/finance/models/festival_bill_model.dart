import 'package:cloud_firestore/cloud_firestore.dart';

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
  });

  Map<String, dynamic> toMap() {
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
      'isDeleted': isDeleted,
      'year': year,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'lastEditedBy': lastEditedBy,
      'paidBy': paidBy,
      'isReimbursement': isReimbursement,
      'deletedBy': deletedBy,
      'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
    };
  }

  factory FestivalBillModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    final dynamic amountValue = data['totalAmount'] ?? 0;
    final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();
    
    return FestivalBillModel(
      id: doc.id,
      festivalId: data['festivalId'] ?? '',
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
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : (data['receiptDate'] as Timestamp).toDate(),
      updatedAt: data['updatedAt'] != null
          ? (data['updatedAt'] as Timestamp).toDate()
          : (data['receiptDate'] as Timestamp).toDate(),
      lastEditedBy: data['lastEditedBy'],
      paidBy: data['paidBy'],
      isReimbursement: data['isReimbursement'] ?? false,
      deletedBy: data['deletedBy'],
      deletedAt: data['deletedAt'] != null ? (data['deletedAt'] as Timestamp).toDate() : null,
    );
  }
}
