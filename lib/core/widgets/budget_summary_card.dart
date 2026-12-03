// lib/core/widgets/budget_summary_card.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/utils/budget.dart';

/// The four-number budget card (Total Funds, Cash Balance, Cash Spent,
/// To Be Paid) used on the dashboard and the festival screen.
class BudgetSummaryCard extends StatelessWidget {
  const BudgetSummaryCard({
    super.key,
    required this.summary,
    this.title,
    this.tintOpacity = 0.3,
  });

  final BudgetSummary summary;

  /// Optional heading, for example "Yearly Budget 2026".
  final String? title;

  /// Strength of the colour wash at the top-left corner.
  final double tintOpacity;

  static final NumberFormat _currency =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.all(16),
      elevation: 2,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [
              scheme.primaryContainer.withValues(alpha: tintOpacity),
              scheme.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _SummaryColumn(amount: summary.totalFunds, label: 'Total Funds'),
                _SummaryColumn(
                  amount: summary.cashBalance,
                  label: 'Cash Balance',
                  color: summary.cashBalance >= 0 ? Colors.green : Colors.red,
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _SummaryColumn(amount: summary.cashSpent, label: 'Cash Spent'),
                _SummaryColumn(amount: summary.pendingDues, label: 'To Be Paid', color: Colors.red),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryColumn extends StatelessWidget {
  const _SummaryColumn({required this.amount, required this.label, this.color});

  final int amount;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          BudgetSummaryCard._currency.format(amount),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color ?? scheme.onSurface),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
      ],
    );
  }
}
