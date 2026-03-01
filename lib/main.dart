// lib/main.dart
// --- FULL FILE (Reverted AppBar Color) ---

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // For kIsWeb
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:provider/provider.dart';

import 'package:mv_app/features/auth/auth_gate.dart';
import 'package:mv_app/features/more/providers/theme_provider.dart';
import 'package:mv_app/firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Only activate App Check on Mobile (Android/iOS) to avoid Web crash
  if (!kIsWeb) {
    await FirebaseAppCheck.instance.activate(
      androidProvider: AndroidProvider.debug,
      appleProvider: AppleProvider.debug,
    );
  }

  runApp(const MyApp());
}

// A beautiful, custom Peacock/Teal color
const mySeedColor = Color(0xFF006A71);

// Define the light theme using Material 3
final lightTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: mySeedColor,
    brightness: Brightness.light,
  ),
  // --- REMOVED AppBarTheme to go back to default style ---
);

// Define the dark theme using Material 3
final darkTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: mySeedColor,
    brightness: Brightness.dark,
  ),
  // --- REMOVED AppBarTheme to go back to default style ---
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ThemeProvider(),
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'MV Sync',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: themeProvider.themeMode,
            home: const AuthGate(),
          );
        },
      ),
    );
  }
}