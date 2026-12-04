// lib/features/finance/screens/festival/expenses_tab.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';

/// The festival's receipts, newest first. Tapping one opens its details;
/// [isReadOnly] (a locked festival, T10) hides edit/delete/settle there.
class ExpensesTab extends StatelessWidget {
  const ExpensesTab({super.key, required this.bills, required this.isReadOnly});

  final List<FestivalBillModel> bills;
  final bool isReadOnly;

  static final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  @override
  Widget build(BuildContext context) {
    if (bills.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text('No receipts uploaded yet.', style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: bills.length,
      itemBuilder: (context, index) {
        final bill = bills[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(
              bill.isReimbursement ? Icons.warning : Icons.check_circle,
              color: bill.isReimbursement ? Colors.red : Colors.green,
            ),
            title: Text(bill.title, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${DateFormat.yMMMd().format(bill.receiptDate)} • ${bill.paidBy ?? 'Unknown'}',
            ),
            trailing: Text(
              _currencyFormat.format(bill.totalAmount),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: bill.isReimbursement ? Colors.red : Colors.green,
              ),
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => BillDetailsScreen(
                    festivalBill: bill,
                    isReadOnly: isReadOnly,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
