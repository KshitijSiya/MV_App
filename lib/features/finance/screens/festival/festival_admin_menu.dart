// lib/features/finance/screens/festival/festival_admin_menu.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/budget_summary_card.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/screens/entry_log_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/utils/budget.dart';

// The Admin's festival settings (rename, lock/unlock, log, delete) and the
// "Locked" banner (T10, D25-D29).

final FinanceService _financeService = FinanceService();
final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

/// The Admin's settings menu in the festival screen's app bar.
class FestivalAdminMenu extends StatelessWidget {
  const FestivalAdminMenu({
    super.key,
    required this.festival,
    required this.budget,
    required this.isLocked,
  });

  final FestivalModel festival;
  final BudgetSummary budget;
  final bool isLocked;

  @override
  Widget build(BuildContext context) {
      return OnlineOnly(child: PopupMenuButton<String>(
        icon: const Icon(Icons.settings),
        onSelected: (val) {
          if (val == 'rename') {
            showRenameFestivalDialog(context, festival);
          } else if (val == 'lock') {
            showLockFestivalDialog(context, festival, budget);
          } else if (val == 'unlock') {
            showUnlockFestivalDialog(context, festival);
          } else if (val == 'log') {
            openFestivalLog(context, festival);
          } else if (val == 'delete') {
            showDeleteFestivalDialog(context, festival);
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            value: 'rename',
            child: Text('Rename Festival'),
          ),
          PopupMenuItem(
            value: isLocked ? 'unlock' : 'lock',
            child: Text(isLocked ? 'Unlock Festival' : 'Lock Festival'),
          ),
          const PopupMenuItem(
            value: 'log',
            child: Text('Festival Log'),
          ),
          // A locked festival can't be deleted: unlock it first (T10).
          if (!isLocked)
            const PopupMenuItem(
              value: 'delete',
              child: Text('Delete Festival', style: TextStyle(color: Colors.red)),
            ),
        ],
      ));
  }
}

/// "Locked" banner above both tabs. The Admin also gets Unlock and, when
/// money is unsettled, "₹X unsettled" (D28).
class LockedBanner extends StatelessWidget {
  const LockedBanner({
    super.key,
    required this.festival,
    required this.isAdmin,
    required this.budget,
  });

  final FestivalModel festival;
  final bool isAdmin;
  final BudgetSummary budget;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.lock, size: 20, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Locked — this festival's records are final.",
                    style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
                  ),
                  if (isAdmin && budget.unsettled > 0)
                    Text(
                      '${_currencyFormat.format(budget.unsettled)} unsettled',
                      style: TextStyle(color: scheme.error, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (isAdmin)
              OnlineOnly(
                child: TextButton(
                  onPressed: () => showUnlockFestivalDialog(context, festival),
                  child: const Text('Unlock'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rename (Admin). Allowed while locked (T10).
void showRenameFestivalDialog(BuildContext context, FestivalModel festival) {
  final controller = TextEditingController(text: festival.name);
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Rename Festival'),
      content: TextField(
        controller: controller,
        decoration: const InputDecoration(labelText: 'Festival Name'),
        autofocus: true,
        inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
      ),
      actions: [
        TextButton(
          child: const Text('Cancel'),
          onPressed: () => Navigator.of(ctx).pop(),
        ),
        AsyncActionButton(
          label: 'Save',
          onPressed: () async {
            if (controller.text.trim().isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('Please enter a festival name.')),
              );
              return;
            }
            final ok = await runSafeSave(
              ctx,
              () => _financeService.updateFestival(
                festivalId: festival.id,
                newName: controller.text.trim(),
              ),
            );
            if (!ok) return;
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
        ),
      ],
    ),
  );
}

/// Move to Trash (Admin): type the name to confirm. On success the festival
/// screen closes ([hostContext] is the screen's context).
void showDeleteFestivalDialog(BuildContext hostContext, FestivalModel festival) {
  final controller = TextEditingController();
  bool isMatch = false;

  showDialog(
    context: hostContext,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) {
        return AlertDialog(
          title: const Text('Delete Festival?', style: TextStyle(color: Colors.red)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This moves "${festival.name}" and all of its receipts and collections to Trash. The Admin can restore it there for ${AppLimits.trashRetentionDays} days; after that it is deleted for good.',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Text('Please type "${festival.name}" to confirm:'),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Type festival name',
                ),
                autofocus: true,
                onChanged: (val) {
                  setDialogState(() {
                    isMatch = val.trim() == festival.name;
                  });
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AsyncActionButton(
              label: 'Delete',
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: !isMatch
                  ? null
                  : () async {
                      final user = ctx.read<CurrentUserProvider>();
                      final ok = await runSafeSave(
                        ctx,
                        () => _financeService.deleteFestival(
                          festivalId: festival.id,
                          deletedBy: user.uidOrEmpty,
                          deletedByUsername: user.username,
                        ),
                        timeout: AppLimits.bulkJobTimeout,
                      );
                      if (!ok) return;
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (hostContext.mounted) Navigator.of(context).pop();
                    },
            ),
          ],
        );
      }
    ),
  );
}

/// Festival Log (Admin): lock and unlock events with reasons.
void openFestivalLog(BuildContext context, FestivalModel festival) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) => EntryLogScreen.festival(festivalId: festival.id, title: festival.name),
    ),
  );
}

/// Manual lock: shows the budget, warns about unsettled money but still
/// allows it (D28). No PDF step (D29).
void showLockFestivalDialog(BuildContext context, FestivalModel festival, BudgetSummary budget) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Lock ${festival.name}?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Its receipts, collections, notes, to-dos and memories become final. '
              'Nobody can change them, the Admin included, until it is unlocked. Export still works.',
            ),
            BudgetSummaryCard(summary: budget),
            if (budget.unsettled > 0)
              Row(
                children: [
                  Icon(Icons.warning_amber, color: Theme.of(ctx).colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_currencyFormat.format(budget.unsettled)} still unsettled. Lock anyway?',
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          child: const Text('Cancel'),
          onPressed: () => Navigator.of(ctx).pop(),
        ),
        AsyncActionButton(
          label: budget.unsettled > 0 ? 'Lock anyway' : 'Lock',
          onPressed: () async {
            final user = ctx.read<CurrentUserProvider>();
            final ok = await runSafeSave(
              ctx,
              () => _financeService.lockFestival(
                festivalId: festival.id,
                lockedBy: user.uidOrEmpty,
                lockedByUsername: user.username,
              ),
              successMessage: '${festival.name} is locked.',
            );
            if (ok && ctx.mounted) Navigator.of(ctx).pop();
          },
        ),
      ],
    ),
  );
}

/// Deliberate unlock (D25): type the exact name and a reason. Works for a
/// manual lock and an auto-lock; restarts the 30-day clock (D26).
void showUnlockFestivalDialog(BuildContext context, FestivalModel festival) {
  final nameController = TextEditingController();
  final reasonController = TextEditingController();

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) {
        final canUnlock = nameController.text.trim() == festival.name &&
            reasonController.text.trim().isNotEmpty;
        return AlertDialog(
          title: Text('Unlock ${festival.name}?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unlocking lets people change its records again. The unlock and its reason are saved in the festival log.',
                ),
                const SizedBox(height: 16),
                Text('Type "${festival.name}" to confirm:'),
                const SizedBox(height: 8),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Type festival name',
                  ),
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Reason',
                  ),
                  maxLength: AppLimits.maxUnlockReasonLength,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AsyncActionButton(
              label: 'Unlock',
              onPressed: !canUnlock
                  ? null
                  : () async {
                      final user = ctx.read<CurrentUserProvider>();
                      final ok = await runSafeSave(
                        ctx,
                        () => _financeService.unlockFestival(
                          festivalId: festival.id,
                          reason: reasonController.text.trim(),
                          unlockedBy: user.uidOrEmpty,
                          unlockedByUsername: user.username,
                        ),
                        successMessage: '${festival.name} is unlocked.',
                      );
                      if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    },
            ),
          ],
        );
      },
    ),
  );
}
