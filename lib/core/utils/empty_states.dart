// lib/core/utils/empty_states.dart
import 'package:flutter/material.dart';

class EmptyState extends StatelessWidget {
  final String emoji;
  final String message;
  final String? subtitle;

  const EmptyState({
    super.key,
    required this.emoji,
    required this.message,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              emoji,
              style: const TextStyle(fontSize: 48),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Predefined empty states
class EmptyStates {
  static const Widget noFunds = EmptyState(
    emoji: '🎯',
    message: 'No funds yet',
    subtitle: 'Tap + to add your first fund',
  );

  static const Widget noBills = EmptyState(
    emoji: '📝',
    message: 'No bills yet',
    subtitle: 'Add bills to track expenses',
  );

  static const Widget noBillsInCategory = EmptyState(
    emoji: '📝',
    message: 'No bills in this category yet',
  );

  static const Widget noCategories = EmptyState(
    emoji: '📂',
    message: 'No categories yet',
    subtitle: 'Create one to start tracking expenses',
  );

  static const Widget noCategoriesThisYear = EmptyState(
    emoji: '📂',
    message: 'No festival categories found for this year',
  );
}
