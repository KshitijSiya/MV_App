import 'package:cloud_firestore/cloud_firestore.dart';

class TodoItemModel {
  final String id;
  final String text;
  final bool isDone;
  final String createdBy;
  final String creatorName;
  final String completedByName;
  final DateTime createdAt;

  TodoItemModel({
    required this.id,
    required this.text,
    this.isDone = false,
    required this.createdBy,
    required this.creatorName,
    this.completedByName = '',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'isDone': isDone,
      'createdBy': createdBy,
      'creatorName': creatorName,
      'completedByName': completedByName,
      // Items live in an array, where Firestore can't put a server timestamp.
      // T07 turns items into a map and switches this to server time.
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory TodoItemModel.fromMap(String id, Map<String, dynamic> data) {
    return TodoItemModel(
      id: id,
      text: data['text'] ?? '',
      isDone: data['isDone'] ?? false,
      createdBy: data['createdBy'] ?? '',
      creatorName: data['creatorName'] ?? 'Unknown',
      completedByName: data['completedByName'] ?? '',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}

class TodoGroupModel {
  final String id;
  final String title;
  final List<TodoItemModel> items;
  final String createdBy;
  final String creatorName;
  final DateTime createdAt;

  TodoGroupModel({
    required this.id,
    required this.title,
    required this.items,
    required this.createdBy,
    required this.creatorName,
    required this.createdAt,
  });

  int get completedCount => items.where((i) => i.isDone).length;
  bool get isAllDone => items.isNotEmpty && completedCount == items.length;

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'items': items.map((i) => i.toMap()).toList(),
      'createdBy': createdBy,
      'creatorName': creatorName,
      'createdAt': FieldValue.serverTimestamp(), // server time (CONVENTIONS §6)
    };
  }

  factory TodoGroupModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final rawItems = data['items'] as List<dynamic>? ?? [];
    final items = rawItems.asMap().entries.map((entry) {
      final itemData = entry.value as Map<String, dynamic>;
      return TodoItemModel.fromMap(entry.key.toString(), itemData);
    }).toList();

    return TodoGroupModel(
      id: doc.id,
      title: data['title'] ?? '',
      items: items,
      createdBy: data['createdBy'] ?? '',
      creatorName: data['creatorName'] ?? 'Unknown',
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}
