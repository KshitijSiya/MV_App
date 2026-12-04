import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/firestore_writer.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/features/finance/utils/festival_lock.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/member_contact_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';

class HubService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _festivalSub(String festivalId, String sub) =>
      _firestore.collection('festivals').doc(festivalId).collection(sub);

  /// Writes [build] in one transaction that first checks the festival isn't
  /// locked (T10) and also sets festivals/{id}.lastActivityAt (D26).
  /// Vendors and member contacts are global, so they don't use this.
  Future<void> _festivalWrite(String festivalId, void Function(FirestoreWriter w) build) =>
      runFestivalWrite<void>(_firestore, festivalId, (tx, w) async => build(w));

  // ===== MEMBER & COMMITTEE DIRECTORY =====
  Stream<List<MemberContactModel>> getMemberContactsStream() {
    return _firestore
        .collection('member_contacts')
        .orderBy('name', descending: false)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MemberContactModel.fromFirestore(doc))
            .toList());
  }

  Future<void> addMemberContact(MemberContactModel member) async {
    await commitWrites(_firestore, (w) => w.set(_firestore.collection('member_contacts').doc(), member.toMap()));
  }

  Future<void> updateMemberContact(String memberId, Map<String, dynamic> data) async {
    await commitWrites(_firestore, (w) => w.update(_firestore.collection('member_contacts').doc(memberId), data));
  }

  Future<void> deleteMemberContact(String memberId) async {
    await commitWrites(_firestore, (w) => w.delete(_firestore.collection('member_contacts').doc(memberId)));
  }

  // ===== VENDORS (GLOBAL DIRECTORY) =====
  Stream<List<VendorModel>> getGlobalVendorsStream() {
    return _firestore
        .collection('vendors')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => VendorModel.fromFirestore(doc))
            .toList());
  }

  Future<void> addGlobalVendor(VendorModel vendor) async {
    await commitWrites(_firestore, (w) => w.set(_firestore.collection('vendors').doc(), vendor.toMap()));
  }

  Future<void> updateVendor(String vendorId, Map<String, dynamic> data) async {
    await commitWrites(_firestore, (w) => w.update(_firestore.collection('vendors').doc(vendorId), data));
  }

  Future<void> deleteVendor(String vendorId) async {
    await commitWrites(_firestore, (w) => w.delete(_firestore.collection('vendors').doc(vendorId)));
  }
  // ===== NOTES =====
  Stream<List<NoteModel>> getNotesStream(String festivalId) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('notes')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => NoteModel.fromFirestore(doc))
            .toList());
  }

  Future<void> addNote({
    required String festivalId,
    required NoteModel note,
  }) =>
      _festivalWrite(festivalId, (w) => w.set(_festivalSub(festivalId, 'notes').doc(), note.toMap()));

  Future<void> updateNote({
    required String festivalId,
    required String noteId,
    required Map<String, dynamic> data,
  }) {
    data['updatedAt'] = FieldValue.serverTimestamp();
    return _festivalWrite(festivalId, (w) => w.update(_festivalSub(festivalId, 'notes').doc(noteId), data));
  }

  Future<void> deleteNote({
    required String festivalId,
    required String noteId,
  }) =>
      _festivalWrite(festivalId, (w) => w.delete(_festivalSub(festivalId, 'notes').doc(noteId)));

  // ===== TODO GROUPS =====
  Stream<List<TodoGroupModel>> getTodoGroupsStream(String festivalId) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('todos')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => TodoGroupModel.fromFirestore(doc))
            .toList());
  }

  Future<void> addTodoGroup({
    required String festivalId,
    required TodoGroupModel group,
  }) =>
      _festivalWrite(festivalId, (w) => w.set(_festivalSub(festivalId, 'todos').doc(), group.toCreateMap()));

  /// A new stable id for a to-do item (a Firestore auto id: letters and
  /// digits only, so it is safe inside an `items.<id>` field path).
  String newTodoItemId() => _firestore.collection('_').doc().id;

  /// Runs one to-do change in a transaction, touching only the items it
  /// changes, so two people editing different items never overwrite each
  /// other (T07, D30). Checks the festival lock (T10) and adds
  /// festivals/{id}.lastActivityAt (D26), via [runFestivalWrite].
  ///
  /// [changes] gets the group's CURRENT items (id → fields, read on the
  /// server) and returns field paths relative to `items`, for example
  /// `{'abc.isDone': true}` or `{'abc': FieldValue.delete()}`.
  ///
  /// An old group whose `items` is still an array is converted to the map
  /// format here first (every item and field kept, ids `l0`, `l1`… in array
  /// order), then the change is applied, all in the same transaction.
  Future<void> _todoItemsWrite(
    String festivalId,
    String groupId,
    Map<String, Object?> Function(Map<String, Map<String, dynamic>> items) changes,
  ) {
    final ref = _festivalSub(festivalId, 'todos').doc(groupId);
    return runFestivalWrite<void>(_firestore, festivalId, (tx, w) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        throw const SafeSaveException('This checklist was deleted.');
      }
      final rawItems = snap.data()?['items'];
      final items = TodoGroupModel.readItemsMap(rawItems);
      final change = changes(items);

      if (rawItems is Map) {
        // New format: only the changed fields.
        if (change.isNotEmpty) {
          w.update(ref, {for (final e in change.entries) 'items.${e.key}': e.value});
        }
      } else {
        // Old array format: convert, apply the change, write the whole map once.
        for (final e in change.entries) {
          final dot = e.key.indexOf('.');
          if (dot < 0) {
            if (e.value is FieldValue) {
              items.remove(e.key); // FieldValue.delete()
            } else {
              items[e.key] = Map<String, dynamic>.from(e.value as Map);
            }
          } else {
            items[e.key.substring(0, dot)]?[e.key.substring(dot + 1)] = e.value;
          }
        }
        w.update(ref, {'items': items});
      }
    });
  }

  /// Tick or untick one item: `isDone` and `completedByName` only.
  Future<void> setTodoItemDone({
    required String festivalId,
    required String groupId,
    required String itemId,
    required bool isDone,
    required String username,
  }) =>
      _todoItemsWrite(festivalId, groupId, (items) {
        if (!items.containsKey(itemId)) {
          throw const SafeSaveException('This item was removed.');
        }
        return {
          '$itemId.isDone': isDone,
          '$itemId.completedByName': isDone ? username : '',
        };
      });

  /// Tick or untick every item of a group (a group action).
  Future<void> setAllTodoItemsDone({
    required String festivalId,
    required String groupId,
    required bool isDone,
    required String username,
  }) =>
      _todoItemsWrite(festivalId, groupId, (items) => {
            for (final id in items.keys) ...{
              '$id.isDone': isDone,
              '$id.completedByName': isDone ? username : '',
            },
          });

  /// Adds items at the end of the group (order = current max + 1, + 2, …).
  Future<void> addTodoItems({
    required String festivalId,
    required String groupId,
    required List<String> texts,
    required String createdBy,
    required String creatorName,
  }) =>
      _todoItemsWrite(festivalId, groupId, (items) {
        var order = items.values
            .map((i) => i['order'])
            .whereType<num>()
            .fold<int>(-1, (max, o) => o > max ? o.toInt() : max);
        return {
          for (final text in texts)
            newTodoItemId(): TodoItemModel(
              id: '',
              text: text,
              createdBy: createdBy,
              creatorName: creatorName,
              createdAt: DateTime.now(), // not stored: toCreateMap uses server time
              order: ++order,
            ).toCreateMap(),
        };
      });

  /// Removes one item (`items.<id>` deleted).
  Future<void> removeTodoItem({
    required String festivalId,
    required String groupId,
    required String itemId,
  }) =>
      _todoItemsWrite(festivalId, groupId, (items) => {itemId: FieldValue.delete()});

  Future<void> updateTodoGroupTitle({
    required String festivalId,
    required String groupId,
    required String title,
  }) =>
      _festivalWrite(festivalId, (w) => w.update(_festivalSub(festivalId, 'todos').doc(groupId), {
            'title': title,
          }));

  Future<void> deleteTodoGroup({
    required String festivalId,
    required String groupId,
  }) =>
      _festivalWrite(festivalId, (w) => w.delete(_festivalSub(festivalId, 'todos').doc(groupId)));

  // ===== MEMORIES =====

  Stream<List<MemoryModel>> getMemoriesStream(String festivalId) {
    return _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('memories')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MemoryModel.fromFirestore(doc))
            .toList());
  }

  /// Memory docs use fixed ids `slot1` … `slot<max>` (T07, D31), so two
  /// people adding at the same moment can never go past the limit.
  static List<String> get memorySlotIds =>
      [for (var i = 1; i <= AppLimits.maxMemories; i++) 'slot$i'];

  static const String memoryLimitMessage = 'Memory limit reached (${AppLimits.maxMemories} photos).';

  /// Cheap check before picking/uploading a photo, read from the server.
  /// Returns true when unsure (offline etc.): the save's transaction is the
  /// real check, and the upload step stops offline anyway.
  Future<bool> canAddMemory(String festivalId) async {
    try {
      final snapshot = await _festivalSub(festivalId, 'memories')
          .get(const GetOptions(source: Source.server));
      return snapshot.docs.length < AppLimits.maxMemories;
    } catch (_) {
      return true;
    }
  }

  /// Adds a memory into the first free slot, in a transaction that reads
  /// every slot doc first. Older memories with auto ids (none expected) count
  /// as taking a slot. Throws the limit message when full.
  Future<void> addMemory({
    required String festivalId,
    required MemoryModel memory,
  }) async {
    final col = _festivalSub(festivalId, 'memories');
    final slotIds = memorySlotIds;

    // Queries can't run inside a transaction: count non-slot docs first.
    final all = await col.get(const GetOptions(source: Source.server));
    final otherDocs = all.docs.where((d) => !slotIds.contains(d.id)).length;

    await runFestivalWrite<void>(_firestore, festivalId, (tx, w) async {
      final freeSlots = <String>[];
      for (final id in slotIds) {
        final snap = await tx.get(col.doc(id));
        if (!snap.exists) freeSlots.add(id);
      }
      // Non-slot docs take the free slots first; what's left can be used.
      final usable = freeSlots.length - otherDocs;
      if (usable <= 0) throw const SafeSaveException(memoryLimitMessage);

      w.set(col.doc(freeSlots.first), memory.toMap());
    });
  }

  Future<void> deleteMemory({
    required String festivalId,
    required String memoryId,
  }) =>
      _festivalWrite(festivalId, (w) => w.delete(_festivalSub(festivalId, 'memories').doc(memoryId)));
}
