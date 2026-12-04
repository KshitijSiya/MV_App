// lib/core/utils/empty_states.dart
import 'package:flutter/material.dart';

/// A centred icon + message for an empty list. Uses a Material icon, not an
/// emoji, so it shows on web too (CONVENTIONS §15).
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? subtitle;

  const EmptyState({
    super.key,
    required this.icon,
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
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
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
    icon: Icons.savings_outlined,
    message: 'No funds yet',
    subtitle: 'Tap + to add your first fund',
  );

  static const Widget noBills = EmptyState(
    icon: Icons.receipt_long_outlined,
    message: 'No bills yet',
    subtitle: 'Add bills to track expenses',
  );

  static const Widget noBillsInCategory = EmptyState(
    icon: Icons.receipt_long_outlined,
    message: 'No bills in this category yet',
  );

  static const Widget noCategories = EmptyState(
    icon: Icons.folder_open_outlined,
    message: 'No categories yet',
    subtitle: 'Create one to start tracking expenses',
  );

  static const Widget noCategoriesThisYear = EmptyState(
    icon: Icons.folder_open_outlined,
    message: 'No festival categories found for this year',
  );
}
