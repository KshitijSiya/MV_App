import 'package:cloud_firestore/cloud_firestore.dart';

class VendorModel {
  final String id;
  final String name;
  final String phone;
  final String serviceType; // e.g., 'Pandal', 'Sound/Light', 'Dhol', 'Banjo', 'Caterer', 'Electrician', 'General'
  final String notes;
  final String createdBy;
  final DateTime createdAt;

  VendorModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.serviceType,
    this.notes = '',
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'serviceType': serviceType,
      'notes': notes,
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
      serviceType: data['serviceType'] ?? 'General',
      notes: data['notes'] ?? '',
      createdBy: data['createdBy'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}
