// lib/main.dart
// --- FULL FILE (Reverted AppBar Color) ---

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // For kIsWeb
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:provider/provider.dart';

import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/widgets/update_checker.dart';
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
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        // The signed-in user's uid, username and role, from one listener (CONVENTIONS §7).
        ChangeNotifierProvider(create: (_) => CurrentUserProvider(), lazy: false),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'MV Sync',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: themeProvider.themeMode,
            builder: (context, child) {
              if (kIsWeb) {
                final isDark = themeProvider.themeMode == ThemeMode.dark ||
                    (themeProvider.themeMode == ThemeMode.system &&
                        MediaQuery.platformBrightnessOf(context) == Brightness.dark);
                final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
                final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1);

                return Container(
                  color: bgColor,
                  alignment: Alignment.topCenter,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.symmetric(
                            vertical: BorderSide(color: borderColor, width: 1),
                          ),
                        ),
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                );
              }
              return child ?? const SizedBox.shrink();
            },
            home: const UpdateChecker(child: AuthGate()),
          );
        },
      ),
    );
  }
}
