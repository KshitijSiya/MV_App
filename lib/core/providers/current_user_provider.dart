// lib/core/providers/current_user_provider.dart

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// The signed-in user's uid, username, email and role, from ONE Firestore
/// listener on `users/{uid}` (CONVENTIONS §7).
///
/// Screens read it with `context.watch<CurrentUserProvider>()` (or `select`).
/// Until [isLoaded] is true, screens show the most restrictive UI:
/// no + buttons, no menus.
class CurrentUserProvider extends ChangeNotifier {
  CurrentUserProvider({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance {
    _authSub = _auth.authStateChanges().listen(_onAuthChanged);
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;

  String? _uid;
  String _username = '';
  String _email = '';
  String _role = 'Viewer';
  DateTime? _createdAt;
  bool _isLoaded = false;
  bool? _isFromCache;

  /// Signed-in user's uid, or null when signed out.
  String? get uid => _uid;

  /// Signed-in user's uid, or '' when signed out (handy for comparisons).
  String get uidOrEmpty => _uid ?? '';
  /// Username, or 'Unknown' if it isn't set (same fallback as before T03).
  String get username => _username.isEmpty ? 'Unknown' : _username;
  String get email => _email;
  String get role => _role;

  /// When the account was created (shown on the profile screen).
  DateTime? get createdAt => _createdAt;

  /// True once the user document has been read at least once.
  bool get isLoaded => _isLoaded;
  bool get isAdmin => _isLoaded && _role == 'Admin';
  bool get isMember => _isLoaded && _role == 'Member';
  bool get isViewer => !_isLoaded || _role == 'Viewer';

  /// Whether the latest snapshot of the user doc came from the device cache
  /// (no server connection), or null when signed out / not loaded yet.
  /// [ConnectivityProvider] uses it to spot "network, but no server" (T05).
  bool? get isFromCache => _isFromCache;

  /// Member or Admin, and the role has loaded.
  bool get canWrite => isAdmin || isMember;

  void _onAuthChanged(User? user) {
    if (user?.uid == _uid) return;
    _userSub?.cancel();
    _userSub = null;

    _uid = user?.uid;
    _username = '';
    _email = user?.email ?? '';
    _role = 'Viewer';
    _createdAt = null;
    _isLoaded = false;
    _isFromCache = null;

    if (user != null) {
      // includeMetadataChanges: also hear when the doc switches between cache
      // and server (costs no extra reads). This is the app's one always-open
      // listener, so it doubles as the "server reachable?" signal (T05).
      _userSub = _firestore
          .collection('users')
          .doc(user.uid)
          .snapshots(includeMetadataChanges: true)
          .listen(
        (snap) {
          _isFromCache = snap.metadata.isFromCache;
          final data = snap.data();
          _username = (data?['username'] as String?) ?? '';
          _email = (data?['email'] as String?) ?? user.email ?? '';
          final role = data?['role'];
          _role = role is String && role.isNotEmpty ? role : 'Viewer';
          final created = data?['createdAt'];
          _createdAt = created is Timestamp ? created.toDate() : null;
          _isLoaded = true;
          notifyListeners();
        },
        onError: (Object e) {
          // Most restrictive on error (for example right after sign-out).
          _role = 'Viewer';
          _isLoaded = true;
          notifyListeners();
        },
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userSub?.cancel();
    super.dispose();
  }
}
