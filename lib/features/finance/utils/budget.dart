// lib/features/finance/utils/budget.dart

import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';

/// The four budget numbers, in whole rupees (CONVENTIONS §9).
class BudgetSummary {
  const BudgetSummary({
    required this.totalFunds,
    required this.cashSpent,
    required this.pendingDues,
  });

  /// Sum of all collections (refunds are negative).
  final int totalFunds;

  /// Receipts paid from the fund (not reimbursements).
  final int cashSpent;

  /// Receipts someone paid themselves and is still owed ("To Be Paid").
  final int pendingDues;

  /// Cash in hand: total collections minus cash spent.
  int get cashBalance => totalFunds - cashSpent;

  /// Money still to settle (T10, D28): cash not yet returned (or overspent)
  /// plus what is still owed to people. 0 when the festival is settled.
  int get unsettled => cashBalance.abs() + pendingDues;
}

/// The one place budget maths is done. Pass only the bills and funds that
/// should count (callers already leave out deleted items).
BudgetSummary computeBudget(List<FestivalBillModel> bills, List<FestivalFundModel> funds) {
  var totalFunds = 0;
  for (final f in funds) {
    totalFunds += f.amount;
  }
  var cashSpent = 0;
  var pendingDues = 0;
  for (final b in bills) {
    if (b.isReimbursement) {
      pendingDues += b.totalAmount;
    } else {
      cashSpent += b.totalAmount;
    }
  }
  return BudgetSummary(totalFunds: totalFunds, cashSpent: cashSpent, pendingDues: pendingDues);
}
