// lib/features/auth/auth_gate.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/features/auth/screens/login_screen.dart';
import 'package:mv_app/features/auth/screens/verify_email_screen.dart';
import 'package:mv_app/features/shell/screens/main_shell.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.userChanges(),
        builder: (context, snapshot) {
          // Check if the connection is still loading
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // User is logged in
          if (snapshot.hasData) {
            final user = snapshot.data!;
            if (!user.emailVerified) {
              return VerifyEmailScreen(user: user);
            }
            return const MainShell();
          }
          // User is NOT logged in
          else {
            return const LoginScreen();
          }
        },
      ),
    );
  }
}