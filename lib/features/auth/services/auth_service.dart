import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/auth/models/user_model.dart';

class AuthService {
  // Instance of FirebaseAuth and Firestore
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  User? getCurrentUser() {
    return _firebaseAuth.currentUser;
  }

  // Get current user as UserModel stream
  Stream<UserModel?> getCurrentUserStream() {
    final user = _firebaseAuth.currentUser;
    if (user == null) return Stream.value(null);

    return _firestore
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .map((snapshot) {
          if (snapshot.exists) {
            return UserModel.fromFirestore(snapshot);
          }
          return null;
        });
  }

  // Get current user's name
  Future<String> getCurrentUserName() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return 'Unknown';
    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (doc.exists && doc.data() != null) {
        return doc.data()!['username'] ?? 'Unknown';
      }
    } catch (e) {
      print('Error fetching user name: $e');
    }
    return 'Unknown';
  }

  // Sign in with email AND password
  Future<UserCredential> signInWithEmailAndPassword(String email, String password) async {
    try {
      UserCredential userCredential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw Exception(e.code);
    }
  }

  // Check if username is available before sign-up
  Future<bool> isUsernameAvailable(String username) async {
    final clean = username.trim().toLowerCase();
    if (clean.isEmpty) return false;
    try {
      final doc = await _firestore.collection('usernames').doc(clean).get();
      return !doc.exists;
    } catch (e) {
      return true;
    }
  }

  // Sync existing users to the 'usernames' collection
  Future<void> syncExistingUsernamesToRegistry() async {
    try {
      final user = _firebaseAuth.currentUser;
      if (user == null) return;
      final usersSnapshot = await _firestore.collection('users').get();
      final batch = _firestore.batch();
      bool hasUpdates = false;

      for (final doc in usersSnapshot.docs) {
        final data = doc.data();
        final username = (data['username'] as String?)?.trim() ?? '';
        if (username.isNotEmpty) {
          final usernameRef = _firestore.collection('usernames').doc(username.toLowerCase());
          batch.set(usernameRef, {
            'uid': doc.id,
            'username': username,
            'updatedAt': Timestamp.now(),
          }, SetOptions(merge: true));
          hasUpdates = true;
        }
      }

      if (hasUpdates) {
        await batch.commit();
      }
    } catch (e) {
      print('Username registry sync notice: $e');
    }
  }

  // Sign up with email AND password
  Future<UserCredential> signUpWithEmailAndPassword(String email, String password, String username) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanUsername = username.trim();
    final cleanUsernameLower = cleanUsername.toLowerCase();

    if (cleanUsername.isEmpty) {
      throw Exception('Please enter a username.');
    }

    // 0. Pre-check: verify username is available BEFORE creating auth account
    try {
      final usernameDoc = await _firestore.collection('usernames').doc(cleanUsernameLower).get();
      if (usernameDoc.exists) {
        throw Exception('username-already-in-use');
      }
    } catch (e) {
      if (e.toString().contains('username-already-in-use')) {
        rethrow;
      }
    }

    try {
      // 1. Create the user in Firebase Auth
      UserCredential userCredential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      // 2. Check if username is already taken across users collection
      try {
        final existingUsers = await _firestore.collection('users').get();
        final isTaken = existingUsers.docs.any((doc) {
          if (doc.id == userCredential.user?.uid) return false;
          final existingName = (doc.data()['username'] as String?)?.trim().toLowerCase() ?? '';
          return existingName == cleanUsernameLower;
        });

        if (isTaken) {
          // Rollback: delete the newly created auth user since username is already claimed
          await userCredential.user?.delete();
          throw Exception('username-already-in-use');
        }

        // 3. Write user document and claim username in 'usernames' registry
        final batch = _firestore.batch();
        final userRef = _firestore.collection('users').doc(userCredential.user!.uid);
        final usernameRef = _firestore.collection('usernames').doc(cleanUsernameLower);

        batch.set(userRef, {
          'uid': userCredential.user!.uid,
          'email': cleanEmail,
          'username': cleanUsername,
          'role': 'Viewer', // Assign default 'Viewer' role
          'createdAt': Timestamp.fromDate(DateTime.now()),
          'preferences': {
            'darkMode': false,
          },
        });

        batch.set(usernameRef, {
          'uid': userCredential.user!.uid,
          'username': cleanUsername,
          'createdAt': Timestamp.fromDate(DateTime.now()),
        });

        await batch.commit();

        // 4. Send email verification
        try {
          await userCredential.user?.sendEmailVerification();
        } catch (emailErr) {
          print('Error sending verification email: $emailErr');
        }

        return userCredential;
      } catch (firestoreError) {
        // If anything fails during document creation or uniqueness check, clean up auth account
        if (firestoreError.toString().contains('username-already-in-use')) {
          rethrow;
        }
        await userCredential.user?.delete();
        rethrow;
      }
    } on FirebaseAuthException catch (e) {
      throw Exception(e.code);
    }
  }

  // Sign out
  Future<void> signOut() async {
    return await _firebaseAuth.signOut();
  }

  // Reset Password
  Future<void> resetPassword(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) {
      throw Exception('Please enter your email address.');
    }
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: cleanEmail);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        throw Exception('No account found with this email address.');
      } else if (e.code == 'invalid-email') {
        throw Exception('Please enter a valid email address.');
      }
      throw Exception(e.message ?? e.code);
    }
  }

  // Listen to the current user's role (Real-time)
  Stream<String> getUserRoleStream() {
    final user = _firebaseAuth.currentUser;
    // Safety check: If no user is logged in, they are definitely just a Viewer
    if (user == null) return Stream.value('Viewer');

    return _firestore
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .map((snapshot) {
          if (snapshot.exists && snapshot.data() != null && snapshot.data()!.containsKey('role')) {
            // Return the role from Firestore (e.g., 'Member', 'Admin')
            return snapshot.data()!['role'] as String;
          }
          // Default to 'Viewer' if the field is missing for some reason
          return 'Viewer';
        }
      );
    }
}