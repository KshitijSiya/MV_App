import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/utils/firestore_time.dart';

/// One to-do item. Stored inside its group as `items.<id>` (a map keyed by a
/// stable id, T07), so a tick or removal touches only that item (D30).
class TodoItemModel {
  final String id;
  final String text;
  final bool isDone;
  final String createdBy;
  final String creatorName;
  final String completedByName;
  final DateTime createdAt;

  /// Display position inside the group (lowest first).
  final int order;

  TodoItemModel({
    required this.id,
    required this.text,
    this.isDone = false,
    required this.createdBy,
    required this.creatorName,
    this.completedByName = '',
    required this.createdAt,
    this.order = 0,
  });

  /// Fields for a NEW item. `createdAt` is server time: allowed now that items
  /// live in a map instead of an array (CONVENTIONS §6).
  Map<String, dynamic> toCreateMap() {
    return {
      'text': text,
      'isDone': isDone,
      'createdBy': createdBy,
      'creatorName': creatorName,
      'completedByName': completedByName,
      'createdAt': FieldValue.serverTimestamp(),
      'order': order,
    };
  }

  factory TodoItemModel.fromMap(String id, Map<String, dynamic> data, {int fallbackOrder = 0}) {
    final order = data['order'];
    return TodoItemModel(
      id: id,
      text: data['text'] ?? '',
      isDone: data['isDone'] ?? false,
      createdBy: data['createdBy'] ?? '',
      creatorName: data['creatorName'] ?? 'Unknown',
      completedByName: data['completedByName'] ?? '',
      createdAt: readTime(data['createdAt']),
      order: order is num ? order.toInt() : fallbackOrder,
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

  /// Fields for a NEW group. Items are written as a map keyed by item id.
  Map<String, dynamic> toCreateMap() {
    return {
      'title': title,
      'items': {for (final i in items) i.id: i.toCreateMap()},
      'createdBy': createdBy,
      'creatorName': creatorName,
      'createdAt': FieldValue.serverTimestamp(), // server time (CONVENTIONS §6)
    };
  }

  /// Key used for an item of an old array-format group: its array index.
  /// [HubService] uses the same keys when it converts the group to a map, so
  /// a change to item `l2` lands on the same item after conversion.
  static String legacyItemId(int index) => 'l$index';

  /// Reads `items` in either format into a map of id → item fields:
  /// - new: a map keyed by item id
  /// - old (before v3.9): an array; the index gives the id and the order
  static Map<String, Map<String, dynamic>> readItemsMap(Object? rawItems) {
    if (rawItems is Map) {
      return {
        for (final e in rawItems.entries)
          if (e.value is Map) e.key.toString(): Map<String, dynamic>.from(e.value as Map),
      };
    }
    if (rawItems is List) {
      final result = <String, Map<String, dynamic>>{};
      for (var i = 0; i < rawItems.length; i++) {
        final value = rawItems[i];
        if (value is! Map) continue;
        final item = Map<String, dynamic>.from(value);
        item['order'] ??= i;
        result[legacyItemId(i)] = item;
      }
      return result;
    }
    return {};
  }

  factory TodoGroupModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final items = readItemsMap(data['items'])
        .entries
        .map((e) => TodoItemModel.fromMap(e.key, e.value))
        .toList()
      ..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
      });

    return TodoGroupModel(
      id: doc.id,
      title: data['title'] ?? '',
      items: items,
      createdBy: data['createdBy'] ?? '',
      creatorName: data['creatorName'] ?? 'Unknown',
      createdAt: readTime(data['createdAt']),
    );
  }
}
