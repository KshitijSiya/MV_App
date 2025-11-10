// lib/features/finance/screens/bill_details_screen.dart

import 'package.flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/screens/edit_bill_screen.dart'; // We'll need this for the Edit button
import 'package:mv_app/features/finance/services/finance_service.dart';

class BillDetailsScreen extends StatelessWidget {
  final BillModel bill;
  final String categoryId; // We need this to know "where" the bill is

  const BillDetailsScreen({
    super.key,
    required this.bill,
    required this.categoryId,
  });

  // --- Helper for the 3-dot menu ---
  void _onMenuSelected(String value, BuildContext context) {
    switch (value) {
      case 'edit':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => EditBillScreen(
              bill: bill,
              categoryId: categoryId,
            ),
          ),
        );
        break;
      case 'delete':
        _showDeleteConfirmDialog(context);
        break;
    }
  }

  // --- Helper for deleting ---
  Future<void> _showDeleteConfirmDialog(BuildContext context) async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Are you sure?'),
        content: const Text(
            'Do you want to delete this bill? This is a "soft delete" and it will just be hidden from view.'),
        actions: [
          TextButton(
            child: const Text('No'),
            onPressed: () {
              Navigator.of(ctx).pop();
            },
          ),
          TextButton(
            child: const Text('Yes, Delete'),
            onPressed: () async {
              try {
                // Use the FinanceService to delete
                await FinanceService().deleteBill(
                  categoryId: categoryId,
                  billId: bill.id,
                );
                // Pop the dialog
                Navigator.of(ctx).pop();
                // Pop the details screen
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Bill deleted.')),
                );
              } catch (e) {
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error deleting bill: $e')),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(bill.title),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) => _onMenuSelected(value, context),
            itemBuilder: (BuildContext context) => [
              const PopupMenuItem(
                value: 'edit',
                child: Text('Edit'),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Text('Delete'),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- Bill Details ---
            ListTile(
              leading: const Icon(Icons.calendar_today, color: Colors.blue),
              title: Text(DateFormat.yMMMd().format(bill.receiptDate)),
              subtitle: const Text('Date of Bill'),
            ),
            ListTile(
              leading: const Icon(Icons.currency_rupee, color: Colors.green),
              title: Text(
                '₹ ${bill.totalAmount.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text('Total Amount'),
            ),
            if (bill.description.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.description, color: Colors.orange),
                title: const Text('Description'),
                subtitle: Text(bill.description),
                isThreeLine: true,
              ),
            const Divider(height: 32),

            // --- NEW: RECEIPT IMAGE SECTION ---
            const Text(
              'Receipt',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            // Check if the URL is null or empty
            (bill.imageUrl != null && bill.imageUrl!.isNotEmpty)
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      bill.imageUrl!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      // Show a loading indicator while the image is fetching
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Container(
                          height: 200,
                          alignment: Alignment.center,
                          child: CircularProgressIndicator(
                            value: loadingProgress.expectedTotalBytes != null
                                ? loadingProgress.cumulativeBytesLoaded /
                                    loadingProgress.expectedTotalBytes!
                                : null,
                          ),
                        );
                      },
                      // Show an error icon if the image fails to load
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          height: 200,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: Colors.red[700],
                                size: 40,
                              ),
                              const SizedBox(height: 8),
                              const Text('Could not load image'),
                            ],
                          ),
                        );
                      },
                    ),
                  )
                :
                // This is the widget to show if NO image was uploaded
                Container(
                    height: 100,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Center(
                      child: Text(
                        'No receipt uploaded.',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ),
                  ),
            // --- END OF NEW SECTION ---
          ],
        ),
      ),
    );
  }
}