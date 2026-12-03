import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/firestore_writer.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/member_contact_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';

class HubService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _festivalSub(String festivalId, String sub) =>
      _firestore.collection('festivals').doc(festivalId).collection(sub);

  /// Writes [build] plus festivals/{id}.lastActivityAt in one transaction (D26).
  /// Vendors and member contacts are global, so they don't use this.
  Future<void> _festivalWrite(String festivalId, void Function(FirestoreWriter w) build) =>
      commitWrites(_firestore, (w) {
        build(w);
        queueFestivalActivity(w, _firestore, festivalId);
      });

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
      _festivalWrite(festivalId, (w) => w.set(_festivalSub(festivalId, 'todos').doc(), group.toMap()));

  Future<void> updateTodoGroupItems({
    required String festivalId,
    required String groupId,
    required List<TodoItemModel> items,
  }) =>
      _festivalWrite(festivalId, (w) => w.update(_festivalSub(festivalId, 'todos').doc(groupId), {
            'items': items.map((i) => i.toMap()).toList(),
          }));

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

  Future<bool> canAddMemory(String festivalId) async {
    final snapshot = await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('memories')
        .get();
    return snapshot.docs.length < AppLimits.maxMemories;
  }

  Future<void> addMemory({
    required String festivalId,
    required MemoryModel memory,
  }) =>
      _festivalWrite(festivalId, (w) => w.set(_festivalSub(festivalId, 'memories').doc(), memory.toMap()));

  Future<void> deleteMemory({
    required String festivalId,
    required String memoryId,
  }) =>
      _festivalWrite(festivalId, (w) => w.delete(_festivalSub(festivalId, 'memories').doc(memoryId)));
}
