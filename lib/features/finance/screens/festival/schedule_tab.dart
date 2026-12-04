// lib/features/finance/screens/festival/schedule_tab.dart

import 'package:flutter/material.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';

/// Placeholder Schedule tab of an 'advanced' festival. Kept on purpose as a
/// skeleton for the planned multi-day planner (D34).
class ScheduleTab extends StatelessWidget {
  const ScheduleTab({super.key, required this.festival});

  final FestivalModel festival;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.event_note,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '${festival.name} Daily Schedule',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Aarti timings, Prasad duty assignments, and Visarjan procession timeline.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
