import 'package:cloud_firestore/cloud_firestore.dart';

class TodoItemModel {
  final String id;
  final String text;
  final bool isDone;
  final String createdBy;
  final DateTime createdAt;

  TodoItemModel({
    required this.id,
    required this.text,
    this.isDone = false,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'isDone': isDone,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory TodoItemModel.fromMap(String id, Map<String, dynamic> data) {
    return TodoItemModel(
      id: id,
      text: data['text'] ?? '',
      isDone: data['isDone'] ?? false,
      createdBy: data['createdBy'] ?? '',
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
  final DateTime createdAt;

  TodoGroupModel({
    required this.id,
    required this.title,
    required this.items,
    required this.createdBy,
    required this.createdAt,
  });

  int get completedCount => items.where((i) => i.isDone).length;
  bool get isAllDone => items.isNotEmpty && completedCount == items.length;

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'items': items.map((i) => i.toMap()).toList(),
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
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
      createdAt: data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}
