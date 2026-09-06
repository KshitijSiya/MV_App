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

  // Sign up with email AND password
  Future<UserCredential> signUpWithEmailAndPassword(String email, String password, String username) async {
    try {
      final cleanUsername = username.trim();
      // 0. Check if username is already taken
      final existingUser = await _firestore
          .collection('users')
          .where('username', isEqualTo: cleanUsername)
          .limit(1)
          .get();

      if (existingUser.docs.isNotEmpty) {
        throw Exception('username-already-in-use');
      }

      // 1. Create the user in Firebase Auth
      UserCredential userCredential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // 2. Create a document for the new user in the 'users' collection
      await _firestore.collection('users').doc(userCredential.user!.uid).set({
        'uid': userCredential.user!.uid,
        'email': email,
        'username': cleanUsername,
        'role': 'Viewer', // Assign the default 'Viewer' role as per the brief
        'createdAt': Timestamp.fromDate(DateTime.now()), // Track when user joined
        'preferences': {
          'darkMode': false, // Default to light mode
        },
      });

      return userCredential;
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
    try {
      // First check if the email exists
      final signInMethods = await _firebaseAuth.fetchSignInMethodsForEmail(email);
      
      if (signInMethods.isEmpty) {
        // Account doesn't exist
        throw Exception('Account not found. Please check your email or sign up.');
      }
      
      // Account exists, send reset email
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-email') {
        throw Exception('Invalid email address.');
      }
      throw Exception(e.code);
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