import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class BillCard extends StatelessWidget {
  final Map<String, dynamic> billData;

  const BillCard({super.key, required this.billData});

  @override
  Widget build(BuildContext context) {
    // Safely get the date and format it
    final Timestamp timestamp = billData['receiptDate'] ?? Timestamp.now();
    final DateTime date = timestamp.toDate();
    final String formattedDate = MaterialLocalizations.of(context).formatShortDate(date);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      child: ListTile(
        title: Text(
          billData['vendorName'] ?? 'No Vendor',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text('Added by: ${billData['addedByUsername']} on $formattedDate'),
        trailing: Text(
          '₹${(billData['totalAmount'] ?? 0.0).toStringAsFixed(2)}',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Colors.green,
          ),
        ),
      ),
    );
  }
}