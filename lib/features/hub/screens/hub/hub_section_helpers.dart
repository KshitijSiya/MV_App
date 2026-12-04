// lib/features/hub/screens/hub/hub_section_helpers.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/online_only.dart';

/// Pieces every Hub section uses: empty state, the add button, the delete
/// confirmation and validation messages.
mixin HubSectionHelpers<T extends StatefulWidget> on State<T> {
  /// The festival is locked (T10): festival add buttons are hidden.
  bool get isHubLocked;

  Widget buildEmptyState(IconData icon, String title) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  /// [festivalItem] is false only for global vendors, which a festival lock
  /// doesn't freeze (T10).
  Widget buildAddButton(String label, VoidCallback onPressed, {bool festivalItem = true}) {
    return Builder(
      builder: (context) {
        // Hidden until the role has loaded, and for Viewers (CONVENTIONS §7).
        if (!context.watch<CurrentUserProvider>().canWrite) return const SizedBox.shrink();
        if (festivalItem && isHubLocked) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.all(12.0),
          child: SizedBox(
            width: double.infinity,
            child: OnlineOnly(child: ElevatedButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.add),
              label: Text(label),
            )),
          ),
        );
      },
    );
  }

  /// Asks for confirmation, then runs [action] through the safe-save helper.
  void showDeleteConfirmation(String message, Future<void> Function() action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(
            label: 'Delete',
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () async {
              final ok = await runSafeSave(ctx, action);
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  void showValidation(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
