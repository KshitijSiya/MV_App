import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/screens/dashboard_screen.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: DashboardScreen(),
    );
  }
}
