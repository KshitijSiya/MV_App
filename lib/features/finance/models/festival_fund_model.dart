import 'package:cloud_firestore/cloud_firestore.dart';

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
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'festivalId': festivalId,
      'amount': amount,
      'dateReceived': Timestamp.fromDate(dateReceived),
      'year': year,
      'createdBy': createdBy,
      'isDeleted': isDeleted,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'lastEditedBy': lastEditedBy,
      'receivedFrom': receivedFrom,
      'handledBy': handledBy,
    };
  }

  factory FestivalFundModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    final dynamic amountValue = data['amount'] ?? 0;
    final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();

    return FestivalFundModel(
      id: doc.id,
      festivalId: data['festivalId'] ?? '',
      amount: amount,
      dateReceived: (data['dateReceived'] as Timestamp).toDate(),
      year: data['year'] ?? DateTime.now().year,
      createdBy: data['createdBy'] ?? '',
      isDeleted: data['isDeleted'] ?? false,
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : (data['dateReceived'] as Timestamp).toDate(),
      updatedAt: data['updatedAt'] != null
          ? (data['updatedAt'] as Timestamp).toDate()
          : (data['dateReceived'] as Timestamp).toDate(),
      lastEditedBy: data['lastEditedBy'],
      receivedFrom: data['receivedFrom'] ?? 'Unknown',
      handledBy: data['handledBy'] ?? 'Unknown',
    );
  }
}
