import 'package:cloud_firestore/cloud_firestore.dart';

class MemoryModel {
  final String id;
  final String imageUrl;
  final String caption;
  final String createdBy;
  final String creatorName;
  final DateTime createdAt;

  MemoryModel({
    required this.id,
    required this.imageUrl,
    this.caption = '',
    required this.createdBy,
    required this.creatorName,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'imageUrl': imageUrl,
      'caption': caption,
      'createdBy': createdBy,
      'creatorName': creatorName,
      'createdAt': FieldValue.serverTimestamp(), // server time (CONVENTIONS §6)
    };
  }

  factory MemoryModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return MemoryModel(
      id: doc.id,
      imageUrl: data['imageUrl'] ?? '',
      caption: data['caption'] ?? '',
      createdBy: data['createdBy'] ?? '',
      creatorName: data['creatorName'] ?? 'Unknown',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}
