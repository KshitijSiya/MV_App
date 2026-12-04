// lib/features/finance/screens/dashboard/festival_dialogs.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

// Dashboard festival dialogs: add, edit (name + icon) and delete (T11 split).

final FinanceService _financeService = FinanceService();

/// Icons the Admin can pick for a festival.
const Map<String, IconData> festivalIconsMap = {
  'ganpati': Icons.temple_hindu,
  'ganpati_celebration': Icons.diversity_3,
  'diwali': Icons.lightbulb,
  'diwali_lantern': Icons.flare,
  'holi': Icons.color_lens,
  'water_splash': Icons.water_drop,
  'kojagiri': Icons.nights_stay,
  'milk_pot': Icons.soup_kitchen,
  'dahihandi': Icons.emoji_events,
  'pyramid': Icons.groups_3,
  'navratri': Icons.music_note,
  'flag': Icons.flag,
  'food': Icons.restaurant,
  'sports': Icons.sports_cricket,
  'star': Icons.stars,
  'celebration': Icons.celebration,
};

/// New festival in [selectedYear] (Admin).
void showAddFestivalDialog(BuildContext context, {required int selectedYear}) {
  final TextEditingController nameController = TextEditingController();
  String selectedIcon = 'event';
  bool isLoading = false;
  final uid = context.read<CurrentUserProvider>().uid;

  if (uid == null) return;

  showDialog(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Create New Festival'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Festival Name',
                      hintText: 'e.g. Ganpati Festival',
                    ),
                    inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  Text('Year: $selectedYear', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  const Text('Choose Festival Icon:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: festivalIconsMap.entries.map((entry) {
                      final isSelected = selectedIcon == entry.key;
                      return InkWell(
                        onTap: () {
                          setDialogState(() {
                            selectedIcon = entry.key;
                          });
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey.withValues(alpha: 0.3),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Icon(
                            entry.value,
                            color: isSelected
                                ? Theme.of(context).colorScheme.onPrimaryContainer
                                : null,
                            size: 24,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isLoading ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        if (nameController.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Please enter a festival name.')),
                          );
                          return;
                        }
                        setDialogState(() {
                          isLoading = true;
                        });
                        bool ok = false;
                        try {
                          ok = await runSafeSave(
                            context,
                            () => _financeService.addFestival(
                              name: nameController.text.trim(),
                              year: selectedYear,
                              type: 'simple',
                              createdBy: uid,
                              iconName: selectedIcon,
                            ),
                          );
                        } finally {
                          if (ctx.mounted) setDialogState(() => isLoading = false);
                        }
                        if (ok && ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                      },
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Create'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Rename a festival and change its icon (Admin).
void showEditFestivalDialog(BuildContext context, FestivalModel festival) {
  final TextEditingController nameController = TextEditingController(text: festival.name);
  String selectedIcon = festival.iconName;
  bool isLoading = false;

  showDialog(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Edit Festival'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Festival Name',
                    ),
                    inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                  ),
                  const SizedBox(height: 16),
                  const Text('Choose Festival Icon:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: festivalIconsMap.entries.map((entry) {
                      final isSelected = selectedIcon == entry.key;
                      return InkWell(
                        onTap: () {
                          setDialogState(() {
                            selectedIcon = entry.key;
                          });
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey.withValues(alpha: 0.3),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Icon(
                            entry.value,
                            color: isSelected
                                ? Theme.of(context).colorScheme.onPrimaryContainer
                                : null,
                            size: 24,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isLoading ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        if (nameController.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Please enter a festival name.')),
                          );
                          return;
                        }
                        setDialogState(() {
                          isLoading = true;
                        });
                        bool ok = false;
                        try {
                          ok = await runSafeSave(
                            context,
                            () => _financeService.updateFestival(
                              festivalId: festival.id,
                              newName: nameController.text.trim(),
                              iconName: selectedIcon,
                            ),
                          );
                        } finally {
                          if (ctx.mounted) setDialogState(() => isLoading = false);
                        }
                        if (ok && ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                      },
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Move a festival to Trash (Admin), from its dashboard card.
void showDeleteFestivalConfirmation(BuildContext context, FestivalModel festival) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete Festival?'),
      content: Text(
        'Move "${festival.name}" and all of its receipts and collections to Trash? '
        'The Admin can restore it there for ${AppLimits.trashRetentionDays} days.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        AsyncActionButton(
          label: 'Delete',
          filled: true,
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () async {
            final user = ctx.read<CurrentUserProvider>();
            final ok = await runSafeSave(
              ctx,
              () => _financeService.deleteFestival(
                festivalId: festival.id,
                deletedBy: user.uidOrEmpty,
                deletedByUsername: user.username,
              ),
              successMessage: 'Moved "${festival.name}" to Trash',
              timeout: AppLimits.bulkJobTimeout,
            );
            if (ok && ctx.mounted) Navigator.pop(ctx);
          },
        ),
      ],
    ),
  );
}
