// lib/main.dart
// --- FULL FILE (Reverted AppBar Color) ---

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // For kIsWeb
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:provider/provider.dart';

import 'package:mv_app/core/providers/connectivity_provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/widgets/offline_banner.dart';
import 'package:mv_app/core/widgets/update_checker.dart';
import 'package:mv_app/features/auth/auth_gate.dart';
import 'package:mv_app/features/more/providers/theme_provider.dart';
import 'package:mv_app/firebase_options.dart';

const bool _useEmulator = bool.fromEnvironment('USE_EMULATOR');
const String _emulatorHost = String.fromEnvironment('EMULATOR_HOST', defaultValue: 'localhost');

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Debug only: talk to the local Firebase emulators instead of the live
  // project (T12 rules click-through, see tools/rules-tests/README.md). Off
  // unless built with --dart-define=USE_EMULATOR=true; never in release.
  if (kDebugMode && _useEmulator) {
    FirebaseFirestore.instance.useFirestoreEmulator(_emulatorHost, 8080);
    await FirebaseAuth.instance.useAuthEmulator(_emulatorHost, 9099);
  }

  // Web: keep loaded data on the device so it can be viewed offline (T05,
  // D12). Android/iOS already do this by default, so their settings are left
  // alone. Must run before Firestore is first used. If another tab already
  // holds the cache, the Firebase JS SDK logs a warning and falls back to
  // memory only; it never crashes.
  // (Not with the emulator: its data must not mix with the live cache.)
  if (kIsWeb && !(kDebugMode && _useEmulator)) {
    try {
      FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
    } catch (e) {
      debugPrint('Web offline cache not available: $e');
    }
  }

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
        // Online / offline, for the banner and write buttons (T05, CONVENTIONS §3).
        ChangeNotifierProvider(
          create: (context) => ConnectivityProvider(context.read<CurrentUserProvider>()),
          lazy: false,
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'MV Sync',
            debugShowCheckedModeBanner: false,
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: themeProvider.themeMode,
            builder: (context, outerChild) {
              // Offline banner above every screen (T05).
              final child = OfflineBannerFrame(child: outerChild ?? const SizedBox.shrink());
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
                        child: child,
                      ),
                    ),
                  ),
                );
              }
              return child;
            },
            home: const UpdateChecker(child: AuthGate()),
          );
        },
      ),
    );
  }
}
