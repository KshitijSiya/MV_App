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
}
