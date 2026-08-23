import 'package:cloud_firestore/cloud_firestore.dart';

class VendorModel {
  final String id;
  final String name;
  final String phone;
  final String notes;
  final List<String> festivalIds; // Mapped festivals
  final String? originFestivalName;
  final int? originYear;
  final String createdBy;
  final DateTime createdAt;

  VendorModel({
    required this.id,
    required this.name,
    required this.phone,
    this.notes = '',
    required this.festivalIds,
    this.originFestivalName,
    this.originYear,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'notes': notes,
      'festivalIds': festivalIds,
      'originFestivalName': originFestivalName,
      'originYear': originYear,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory VendorModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return VendorModel(
      id: doc.id,
      name: data['name'] ?? '',
      phone: data['phone'] ?? '',
      notes: data['notes'] ?? '',
      festivalIds: List<String>.from(data['festivalIds'] ?? []),
      originFestivalName: data['originFestivalName'],
      originYear: data['originYear'],
      createdBy: data['createdBy'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}
