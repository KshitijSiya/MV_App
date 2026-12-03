import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/models/member_contact_model.dart';
import 'package:mv_app/features/hub/models/note_model.dart';
import 'package:mv_app/features/hub/models/todo_group_model.dart';
import 'package:mv_app/features/hub/models/memory_model.dart';

class HubService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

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
    await _firestore
        .collection('member_contacts')
        .add(member.toMap());
  }

  Future<void> updateMemberContact(String memberId, Map<String, dynamic> data) async {
    await _firestore
        .collection('member_contacts')
        .doc(memberId)
        .update(data);
  }

  Future<void> deleteMemberContact(String memberId) async {
    await _firestore
        .collection('member_contacts')
        .doc(memberId)
        .delete();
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
    await _firestore
        .collection('vendors')
        .add(vendor.toMap());
  }

  Future<void> updateVendor(String vendorId, Map<String, dynamic> data) async {
    await _firestore
        .collection('vendors')
        .doc(vendorId)
        .update(data);
  }

  Future<void> deleteVendor(String vendorId) async {
    await _firestore
        .collection('vendors')
        .doc(vendorId)
        .delete();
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
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('notes')
        .add(note.toMap());
  }

  Future<void> updateNote({
    required String festivalId,
    required String noteId,
    required Map<String, dynamic> data,
  }) async {
    data['updatedAt'] = Timestamp.fromDate(DateTime.now());
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('notes')
        .doc(noteId)
        .update(data);
  }

  Future<void> deleteNote({
    required String festivalId,
    required String noteId,
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('notes')
        .doc(noteId)
        .delete();
  }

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
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('todos')
        .add(group.toMap());
  }

  Future<void> updateTodoGroupItems({
    required String festivalId,
    required String groupId,
    required List<TodoItemModel> items,
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('todos')
        .doc(groupId)
        .update({
      'items': items.map((i) => i.toMap()).toList(),
    });
  }

  Future<void> updateTodoGroupTitle({
    required String festivalId,
    required String groupId,
    required String title,
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('todos')
        .doc(groupId)
        .update({
      'title': title,
    });
  }

  Future<void> deleteTodoGroup({
    required String festivalId,
    required String groupId,
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('todos')
        .doc(groupId)
        .delete();
  }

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
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('memories')
        .add(memory.toMap());
  }

  Future<void> deleteMemory({
    required String festivalId,
    required String memoryId,
  }) async {
    await _firestore
        .collection('festivals')
        .doc(festivalId)
        .collection('memories')
        .doc(memoryId)
        .delete();
  }
}
