import 'package:cloud_firestore/cloud_firestore.dart';

class FestivalModel {
  final String id;
  final String name;
  final int year;
  final String type; // 'simple' or 'advanced'
  final DateTime startDate;
  final DateTime endDate;
  final bool isDeleted;
  final String createdBy;
  final DateTime createdAt;

  FestivalModel({
    required this.id,
    required this.name,
    required this.year,
    required this.type,
    required this.startDate,
    required this.endDate,
    this.isDeleted = false,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'year': year,
      'type': type,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'isDeleted': isDeleted,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory FestivalModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FestivalModel(
      id: doc.id,
      name: data['name'] ?? '',
      year: data['year'] ?? 0,
      type: data['type'] ?? 'simple',
      startDate: data['startDate'] != null
          ? (data['startDate'] as Timestamp).toDate()
          : DateTime.now(),
      endDate: data['endDate'] != null
          ? (data['endDate'] as Timestamp).toDate()
          : DateTime.now().add(const Duration(days: 7)),
      isDeleted: data['isDeleted'] ?? false,
      createdBy: data['createdBy'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}
