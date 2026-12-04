import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/utils/firestore_time.dart';

class FestivalFundModel {
  final String id;
  final String festivalId;
  final int amount; // Whole rupees, allows negative for refunds
  final DateTime dateReceived;
  final int year;
  final String createdBy;
  final bool isDeleted;
  
  // Accountability fields
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? lastEditedBy;
  
  // Fund details
  final String receivedFrom;
  final String handledBy;

  // Soft delete (CONVENTIONS §5)
  final String? deletedBy;
  final DateTime? deletedAt;

  /// Why it is in Trash (T09, D22): 'individual' or 'festival'
  /// (see DeleteReason). Null for old items until the Admin's app
  /// backfills it.
  final String? deleteReason;

  FestivalFundModel({
    required this.id,
    required this.festivalId,
    required this.amount,
    required this.dateReceived,
    required this.year,
    required this.createdBy,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.lastEditedBy,
    required this.receivedFrom,
    required this.handledBy,
    this.deletedBy,
    this.deletedAt,
    this.deleteReason,
  });

  /// Fields for a new collection. Times come from the server (CONVENTIONS §6).
  /// Collections are never edited (D8): delete and re-add instead.
  Map<String, dynamic> toCreateMap({required String id, required String festivalId}) {
    return {
      'id': id,
      'festivalId': festivalId,
      'amount': amount,
      'dateReceived': Timestamp.fromDate(dateReceived),
      'year': year,
      'createdBy': createdBy,
      'isDeleted': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastEditedBy': null,
      'receivedFrom': receivedFrom,
      'handledBy': handledBy,
    };
  }

  factory FestivalFundModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    final dynamic amountValue = data['amount'] ?? 0;
    final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();
    final dateReceived = readTime(data['dateReceived']);
    // Missing (old data) → date received; present but pending (just written) → now.
    DateTime timeOr(String key) => data.containsKey(key) ? readTime(data[key]) : dateReceived;

    return FestivalFundModel(
      id: doc.id,
      festivalId: data['festivalId'] ?? '',
      amount: amount,
      dateReceived: dateReceived,
      year: data['year'] ?? DateTime.now().year,
      createdBy: data['createdBy'] ?? '',
      isDeleted: data['isDeleted'] ?? false,
      createdAt: timeOr('createdAt'),
      updatedAt: timeOr('updatedAt'),
      lastEditedBy: data['lastEditedBy'],
      receivedFrom: data['receivedFrom'] ?? 'Unknown',
      handledBy: data['handledBy'] ?? 'Unknown',
      deletedBy: data['deletedBy'],
      deletedAt: readTimeOrNull(data['deletedAt']),
      deleteReason: data['deleteReason'] as String?,
    );
  }
}
