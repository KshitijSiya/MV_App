// lib/core/utils/toast_utils.dart
import 'package:flutter/material.dart';

class ToastUtils {
  /// Shows a friendly success toast with emoji
  static void showSuccess(BuildContext context, String message) {
    if (!context.mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✅ $message'),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Shows a friendly error toast with emoji
  static void showError(BuildContext context, String message) {
    if (!context.mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('❌ $message'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// Shows an info toast with emoji
  static void showInfo(BuildContext context, String message) {
    if (!context.mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ℹ️ $message'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

// Predefined friendly toast messages
class ToastMessages {
  // Fund messages
  static const fundAdded = 'Fund added! 💰';
  static const fundDeleted = 'Fund deleted! ✨';
  
  // Bill messages
  static const billAdded = 'Bill added! 📝';
  static const billUpdated = 'Bill updated! ✏️';
  static const billDeleted = 'Bill deleted! ✨';
  
  // Category messages
  static const categoryCreated = 'Category created! 📂';
  static const categoryUpdated = 'Category updated! ✏️';
  static const categoryDeleted = 'Category deleted! ✨';
  
  // Auth messages
  static const loginSuccess = 'Welcome back! 👋';
  static const signupSuccess = 'Account created! 🎉';
  static const logoutSuccess = 'Logged out! 👋';
  static const passwordResetSent = 'Password reset email sent! Check your inbox. 📧';
  
  // Generic messages
  static const changesSaved = 'Changes saved! ✅';
  static const actionCancelled = 'Action cancelled!';
  static const somethingWentWrong = 'Something went wrong. Please try again.';
}
