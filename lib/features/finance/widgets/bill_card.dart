import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';

class BillCard extends StatelessWidget {
  final BillModel bill;
  final VoidCallback onTap;

  const BillCard({
    super.key,
    required this.bill,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        title: Text(bill.title),
        subtitle: Text(DateFormat.yMMMd().format(bill.receiptDate)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The Amount
            Text(
              '₹${bill.totalAmount.toStringAsFixed(2)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(width: 8),
            // The Dot Indicator
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                // Green if Paid (Fund), Red if Pending (Reimbursement)
                color: bill.isReimbursement ? Colors.red : Colors.green,
              ),
            ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

