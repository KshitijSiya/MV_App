import 'package:cloud_firestore/cloud_firestore.dart';

class MemberContactModel {
  final String id;
  final String name;
  final String phone;
  final String designation; // 'President', 'Vice President', 'Secretary', 'Treasurer', 'Member', 'Others'
  final String createdBy;
  final DateTime createdAt;
  final String? linkedUid;
  final String? linkedUsername;
  final String? linkedEmail;

  MemberContactModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.designation,
    required this.createdBy,
    required this.createdAt,
    this.linkedUid,
    this.linkedUsername,
    this.linkedEmail,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'designation': designation,
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(), // server time (CONVENTIONS §6)
      'linkedUid': linkedUid,
      'linkedUsername': linkedUsername,
      'linkedEmail': linkedEmail,
    };
  }

  factory MemberContactModel.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return MemberContactModel(
      id: doc.id,
      name: data['name'] ?? '',
      phone: data['phone'] ?? '',
      designation: data['designation'] ?? 'Member',
      createdBy: data['createdBy'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
      linkedUid: data['linkedUid'],
      linkedUsername: data['linkedUsername'],
      linkedEmail: data['linkedEmail'],
    );
  }
}
