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
        trailing: Text(
          '₹${bill.totalAmount.toStringAsFixed(2)}',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

