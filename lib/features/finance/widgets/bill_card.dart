import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/finance/utils/amount_input_formatter.dart';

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
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(DateFormat.yMMMd().format(bill.receiptDate)),
            // Show "Added by: [username]" with FutureBuilder
            FutureBuilder<String>(
              future: UserService().getUsernameByUid(bill.createdBy),
              builder: (context, snapshot) {
                final username = snapshot.data ?? 'Unknown';
                return Text(
                  'Added by: $username',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                );
              },
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Amount in Indian format (₹12,34,567) with no decimals
            Text(
              formatAmountInIndian(bill.totalAmount),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(width: 8),
            // Dot Indicator: Green if Paid (Fund), Red if Pending (Reimbursement)
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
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

