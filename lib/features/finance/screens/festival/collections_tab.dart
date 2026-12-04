// lib/features/finance/screens/festival/collections_tab.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/screens/entry_log_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';

/// The festival's collections and refunds, newest first, each with View log
/// and (when allowed and not locked) Delete.
class CollectionsTab extends StatefulWidget {
  const CollectionsTab({
    super.key,
    required this.funds,
    required this.isReadOnly,
    required this.festivalId,
  });

  final List<FestivalFundModel> funds;
  final bool isReadOnly;
  final String festivalId;

  @override
  State<CollectionsTab> createState() => _CollectionsTabState();
}

class _CollectionsTabState extends State<CollectionsTab> {
  final FinanceService _financeService = FinanceService();
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  void _showDeleteFundDialog(FestivalFundModel fund) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Fund Contribution?'),
        content: Text('Are you sure you want to delete the contribution of ${_currencyFormat.format(fund.amount)} from ${fund.receivedFrom}?'),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AsyncActionButton(
            label: 'Delete',
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () async {
              final user = ctx.read<CurrentUserProvider>();
              final uid = user.uid;
              if (uid == null) return;
              final ok = await runSafeSave(
                ctx,
                () => _financeService.deleteFestivalFund(
                  festivalId: widget.festivalId,
                  fundId: fund.id,
                  deletedBy: uid,
                  deletedByUsername: user.username,
                ),
              );
              if (ok && ctx.mounted) {
                Navigator.of(ctx).pop();
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.funds.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.volunteer_activism, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text('No funds collected yet.', style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: widget.funds.length,
      itemBuilder: (context, index) {
        final fund = widget.funds[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: fund.amount < 0
                  ? Colors.red.withValues(alpha: 0.1)
                  : Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                fund.amount < 0 ? Icons.undo : Icons.currency_rupee,
                color: fund.amount < 0 ? Colors.red : Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            title: Text(fund.receivedFrom, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${DateFormat.yMMMd().format(fund.dateReceived)} • Handled by: ${fund.handledBy}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currencyFormat.format(fund.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: fund.amount < 0 ? Colors.red : Colors.blue,
                  ),
                ),
                Builder(
                  builder: (context) {
                    final user = context.watch<CurrentUserProvider>();
                    final canDelete = !widget.isReadOnly && PermissionService.canDeleteFund(
                      fund: fund,
                      currentUserUid: user.uidOrEmpty,
                      currentUserRole: user.role,
                    );
                    // View log for everyone who can see the list; Delete only when allowed.
                    return PopupMenuButton<String>(
                      onSelected: (val) {
                        if (val == 'log') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => EntryLogScreen.collection(
                                festivalId: widget.festivalId,
                                fundId: fund.id,
                                title: fund.receivedFrom,
                              ),
                            ),
                          );
                        } else if (val == 'delete') {
                          _showDeleteFundDialog(fund);
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'log',
                          child: Text('View log'),
                        ),
                        if (canDelete)
                          PopupMenuItem(
                            value: 'delete',
                            // Needs internet (T05); "View log" works offline.
                            enabled: !isOfflineOf(context),
                            child: const Text('Delete', style: TextStyle(color: Colors.red)),
                          ),
                      ],
                    );
                  }
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
