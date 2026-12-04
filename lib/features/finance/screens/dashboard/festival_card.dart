// lib/features/finance/screens/dashboard/festival_card.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/screens/dashboard/festival_dialogs.dart';
import 'package:mv_app/features/finance/screens/festival/festival_hub_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

/// One festival on the dashboard: icon, name, pin and lock badges, the
/// Admin's "₹X unsettled" (T10) and the Admin's menu (edit, pin, delete).
class FestivalCard extends StatelessWidget {
  const FestivalCard({
    super.key,
    required this.festival,
    required this.isLocked,
    required this.unsettled,
  });

  final FestivalModel festival;
  final bool isLocked;

  /// Money left to settle; only shown to the Admin, only when > 0.
  final int unsettled;

  static final FinanceService _financeService = FinanceService();
  static final NumberFormat _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  @override
  Widget build(BuildContext context) {
    final user = context.watch<CurrentUserProvider>();
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          shape: festival.isPinned
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
                )
              : null,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => FestivalHubScreen(
                    festivalId: festival.id,
                  ),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: festival.isPinned
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      FestivalModel.getIconData(festival.iconName),
                      color: festival.isPinned
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                festival.name,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // Lock icon for everyone (D28).
                            if (isLocked) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: 'Locked',
                                child: Icon(Icons.lock, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                              ),
                            ],
                            if (festival.isPinned) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.push_pin, size: 12, color: Theme.of(context).colorScheme.primary),
                                    const SizedBox(width: 2),
                                    Text(
                                      'ACTIVE',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        // Admin only: money left to settle (D28).
                        if (user.isAdmin && unsettled > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${_currency.format(unsettled)} unsettled',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      if (user.isAdmin) {
                        return OnlineOnly(child: PopupMenuButton<String>(
                          onSelected: (val) {
                            if (val == 'edit') {
                              showEditFestivalDialog(context, festival);
                            } else if (val == 'pin') {
                              runSafeSave(
                                context,
                                () => _financeService.togglePinFestival(
                                  festivalId: festival.id,
                                  isPinned: !festival.isPinned,
                                ),
                              );
                            } else if (val == 'delete') {
                              showDeleteFestivalConfirmation(context, festival);
                            }
                          },
                          itemBuilder: (ctx) => [
                            const PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit, size: 18),
                                  SizedBox(width: 8),
                                  Text('Edit Name & Icon'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'pin',
                              child: Row(
                                children: [
                                  Icon(festival.isPinned ? Icons.push_pin_outlined : Icons.push_pin, size: 18),
                                  SizedBox(width: 8),
                                  Text(festival.isPinned ? 'Unpin Festival' : 'Pin as Active Festival'),
                                ],
                              ),
                            ),
                            // A locked festival can't be deleted: unlock it first (T10).
                            if (!isLocked)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete, size: 18, color: Colors.red),
                                    SizedBox(width: 8),
                                    Text('Delete Festival', style: TextStyle(color: Colors.red)),
                                  ],
                                ),
                              ),
                          ],
                        ));
                      }
                      return const Icon(Icons.chevron_right);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
  }
}
