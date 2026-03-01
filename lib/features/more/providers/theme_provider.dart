import 'package:flutter/material.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ThemeProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  ThemeMode _themeMode = ThemeMode.system;
  
  ThemeMode get themeMode => _themeMode;
  
  ThemeProvider() {
    _loadThemePreference();
  }
  
  Future<void> _loadThemePreference() async {
    final user = _authService.getCurrentUser();
    if (user == null) return;
    
    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (doc.exists) {
        final data = doc.data();
        final preferences = data?['preferences'] as Map<String, dynamic>?;
        final themeModeString = preferences?['themeMode'] as String?;
        
        if (themeModeString != null) {
          _themeMode = _parseThemeMode(themeModeString);
          notifyListeners();
        }
      }
    } catch (e) {
      // Use default theme if error
      _themeMode = ThemeMode.system;
    }
  }
  
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    
    // Save to Firestore
    final user = _authService.getCurrentUser();
    if (user == null) return;
    
    try {
      await _firestore.collection('users').doc(user.uid).update({
        'preferences.themeMode': _themeModeToString(mode),
      });
    } catch (e) {
      // Silently fail - theme still works locally
    }
  }
  
  String _themeModeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
      default:
        return 'system';
    }
  }
  
  ThemeMode _parseThemeMode(String modeString) {
    switch (modeString) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }
}
