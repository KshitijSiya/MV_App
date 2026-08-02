import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/screens/dashboard_screen.dart';
import 'package:mv_app/features/finance/services/migration_service.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {

  @override
  void initState() {
    super.initState();
    _runMigration();
  }

  Future<void> _runMigration() async {
    try {
      debugPrint("Running database migration...");
      await MigrationService().runMigration();
      debugPrint("Database migration completed successfully!");
    } catch (e) {
      debugPrint("Database migration failed: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      // We removed the BottomNavigationBar completely.
      // The shell now routes directly to the main dashboard/hub.
      body: DashboardScreen(),
    );
  }
}

