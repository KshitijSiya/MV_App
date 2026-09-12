// lib/features/auth/services/user_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/auth/models/user_model.dart';

/// Service to fetch and manage user data from Firestore
/// Used for displaying usernames, profile info, etc.
class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Simple cache: uid -> username (to reduce Firestore reads)
  static final Map<String, String> _usernameCache = {};

  /// Get full user model by UID
  /// Returns null if user not found
  Future<UserModel?> getUserByUid(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        return UserModel.fromFirestore(doc);
      }
      return null;
    } catch (e) {
      print('Error fetching user: $e');
      return null;
    }
  }

  /// Get username by UID (with caching)
  /// Returns "Unknown" if not found
  /// Checks cache first before querying Firestore
  Future<String> getUsernameByUid(String uid) async {
    // Check cache first
    if (_usernameCache.containsKey(uid)) {
      return _usernameCache[uid]!;
    }

    try {
      final user = await getUserByUid(uid);
      final username = user?.username ?? 'Unknown';
      
      // Cache for future use
      _usernameCache[uid] = username;
      
      return username;
    } catch (e) {
      print('Error fetching username: $e');
      return 'Unknown';
    }
  }

  /// Get current user stream (for profile screen)
  /// Requires currentUserUid to be passed
  Stream<UserModel?> getUserStream(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((snapshot) {
      if (snapshot.exists) {
        return UserModel.fromFirestore(snapshot);
      }
      return null;
    });
  }

  /// Clear username cache (useful for testing or after logout)
  static void clearCache() {
    _usernameCache.clear();
  }

  /// Update user role in Firestore (Admin only)
  /// Used by Admin Panel to promote/demote users
  Future<void> updateUserRole(String uid, String newRole) async {
    final currentUid = _firestore.app.options.projectId; // test fallback
    final currentUserDoc = await _firestore.collection('users').doc(uid).get();
    if (!currentUserDoc.exists) {
      throw Exception('Target user not found.');
    }

    try {
      await _firestore.collection('users').doc(uid).update({
        'role': newRole,
      });
      // Invalidate cache so next fetch gets fresh data
      _usernameCache.remove(uid);
    } catch (e) {
      throw Exception('Error updating user role: $e');
    }
  }

  /// Get all users (for Admin Panel)
  /// Returns list of all registered users
  Future<List<UserModel>> getAllUsers() async {
    try {
      final snapshot = await _firestore.collection('users').get();
      return snapshot.docs
          .map((doc) => UserModel.fromFirestore(doc))
          .toList();
    } catch (e) {
      throw Exception('Error fetching users: $e');
    }
  }

  /// Stream of all users (real-time updates for Admin Panel)
  Stream<List<UserModel>> getAllUsersStream() {
    return _firestore.collection('users').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => UserModel.fromFirestore(doc))
          .toList();
    });
  }

  // --- OWNERSHIP TRANSFER SYSTEM ---

  /// Stream of pending admin transfer
  Stream<AdminTransferModel?> getPendingAdminTransferStream() {
    return _firestore
        .collection('app_config')
        .doc('admin_transfer')
        .snapshots()
        .map((doc) {
      if (doc.exists && doc.data() != null && doc.data()!.isNotEmpty) {
        return AdminTransferModel.fromMap(doc.data()!);
      }
      return null;
    });
  }

  /// Initiate ownership transfer from current Admin to a Member
  Future<void> initiateAdminTransfer({
    required String fromUid,
    required String fromUsername,
    required String toUid,
    required String toUsername,
  }) async {
    final caller = await getUserByUid(fromUid);
    if (caller?.role != 'Admin') {
      throw Exception('Permission denied. Only the active Admin can transfer ownership.');
    }

    await _firestore.collection('app_config').doc('admin_transfer').set({
      'fromUid': fromUid,
      'fromUsername': fromUsername,
      'toUid': toUid,
      'toUsername': toUsername,
      'timestamp': Timestamp.now(),
    });
  }

  /// Cancel a pending admin transfer
  Future<void> cancelAdminTransfer() async {
    await _firestore.collection('app_config').doc('admin_transfer').delete();
  }

  /// Accept an admin transfer (promotes new user to Admin, demotes old user to Member)
  Future<void> acceptAdminTransfer({
    required String newAdminUid,
    required String oldAdminUid,
  }) async {
    // 0. Verify the transfer request actually still exists in Firestore
    final transferDoc = await _firestore.collection('app_config').doc('admin_transfer').get();
    if (!transferDoc.exists) {
      throw Exception('This transfer request is no longer valid or was cancelled by the owner.');
    }
    final data = transferDoc.data() ?? {};
    if (data['toUid'] != newAdminUid || data['fromUid'] != oldAdminUid) {
      throw Exception('Transfer request mismatch or invalid.');
    }

    final batch = _firestore.batch();

    // 1. Promote new admin
    final newAdminRef = _firestore.collection('users').doc(newAdminUid);
    batch.update(newAdminRef, {'role': 'Admin'});

    // 2. Demote old admin to Member
    final oldAdminRef = _firestore.collection('users').doc(oldAdminUid);
    batch.update(oldAdminRef, {'role': 'Member'});

    // 3. Delete transfer document
    final transferRef = _firestore.collection('app_config').doc('admin_transfer');
    batch.delete(transferRef);

    await batch.commit();

    _usernameCache.remove(newAdminUid);
    _usernameCache.remove(oldAdminUid);
  }

  /// Decline an admin transfer
  Future<void> declineAdminTransfer() async {
    await cancelAdminTransfer();
  }
}

class AdminTransferModel {
  final String fromUid;
  final String fromUsername;
  final String toUid;
  final String toUsername;
  final DateTime timestamp;

  AdminTransferModel({
    required this.fromUid,
    required this.fromUsername,
    required this.toUid,
    required this.toUsername,
    required this.timestamp,
  });

  factory AdminTransferModel.fromMap(Map<String, dynamic> data) {
    return AdminTransferModel(
      fromUid: data['fromUid'] ?? '',
      fromUsername: data['fromUsername'] ?? 'Admin',
      toUid: data['toUid'] ?? '',
      toUsername: data['toUsername'] ?? '',
      timestamp: data['timestamp'] != null
          ? (data['timestamp'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }
}

