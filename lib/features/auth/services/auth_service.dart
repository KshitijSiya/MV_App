import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/services/firestore_writer.dart';

class AuthService {
  // Instance of FirebaseAuth and Firestore
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  User? getCurrentUser() {
    return _firebaseAuth.currentUser;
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

      // 2. Claim the username and create the profile in ONE transaction
      //    (T08, D4): the `usernames/{lower}` registry decides. If two people
      //    sign up with the same name at the same moment, only one wins.
      try {
        final uid = userCredential.user!.uid;
        final userRef = _firestore.collection('users').doc(uid);
        final usernameRef = _firestore.collection('usernames').doc(cleanUsernameLower);

        await runWriteTransaction<void>(_firestore, (tx, w) async {
          final claimed = await tx.get(usernameRef);
          if (claimed.exists) {
            throw Exception('username-already-in-use');
          }
          w.set(userRef, {
            'uid': uid,
            'email': cleanEmail,
            'username': cleanUsername,
            'role': 'Viewer', // Assign default 'Viewer' role
            'createdAt': FieldValue.serverTimestamp(),
            'preferences': {
              'darkMode': false,
            },
          });
          w.set(usernameRef, {
            'uid': uid,
            'username': cleanUsername,
            'createdAt': FieldValue.serverTimestamp(),
          });
        });

        // 3. Send email verification
        try {
          await userCredential.user?.sendEmailVerification();
        } catch (emailErr) {
          print('Error sending verification email: $emailErr');
        }

        return userCredential;
      } catch (firestoreError) {
        // Username taken, or the profile couldn't be saved: remove the new
        // Auth account so the email can be used again.
        try {
          await userCredential.user?.delete();
        } catch (_) {}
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
}
