// lib/features/finance/screens/bill_details_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/screens/edit_bill_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';

class BillDetailsScreen extends StatelessWidget {
  final BillModel bill;
  final String categoryId;

  const BillDetailsScreen({
    super.key,
    required this.bill,
    required this.categoryId,
  });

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

                if (!ctx.mounted) return;
                Navigator.of(ctx).pop(); // Pop the dialog

                if (!context.mounted) return;
                Navigator.of(context).pop(); // Pop the details screen
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Bill deleted.')),
                );
              } catch (e) {
                if (!ctx.mounted) return;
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
    final AuthService authService = AuthService();

    return Scaffold(
      appBar: AppBar(
        title: Text(bill.title),
        actions: [
          // Security Check: Only show Edit/Delete if NOT a Viewer
          StreamBuilder<String>(
            stream: authService.getUserRoleStream(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox.shrink();
              }
              // If Viewer, hide options
              if (snapshot.hasData && snapshot.data == 'Viewer') {
                return const SizedBox.shrink();
              }
              // If Member/Admin, show options
              return PopupMenuButton<String>(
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
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Date
            ListTile(
              leading: const Icon(Icons.calendar_today, color: Colors.blue),
              title: Text(DateFormat.yMMMd().format(bill.receiptDate)),
              subtitle: const Text('Date of Bill'),
            ),
            // 2. Amount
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
            
            // 3. Paid By (Corrected: Only one instance)
            if (bill.paidBy != null && bill.paidBy!.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.person, color: Colors.purple),
                title: Text(bill.paidBy!),
                subtitle: const Text('Paid By'),
              ),

            // 4. Payment Status (New)
            ListTile(
              leading: Icon(
                bill.isReimbursement ? Icons.warning : Icons.check_circle,
                color: bill.isReimbursement ? Colors.red : Colors.green,
              ),
              title: Text(
                bill.isReimbursement ? 'Reimbursement Pending' : 'Paid from Fund',
                style: TextStyle(
                  color: bill.isReimbursement ? Colors.red : Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text('Payment Status'),
            ),

            // 5. Description
            if (bill.description.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.description, color: Colors.orange),
                title: const Text('Description'),
                subtitle: Text(bill.description),
                isThreeLine: true,
              ),
            
            const Divider(height: 32),
            const Text(
              'Receipt',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            
            // 6. Image Display
            _buildReceiptImage(bill),
          ],
        ),
      ),
    );
  }

  // Helper method to keep build method clean
  Widget _buildReceiptImage(BillModel bill) {
    // Check Cloudinary URL first, then fallback to Firebase URL (legacy)
    final String? displayUrl = bill.receiptUrl ?? bill.imageUrl;
    
    if (displayUrl != null && displayUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          displayUrl,
          fit: BoxFit.cover,
          width: double.infinity,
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
      );
    }
    
    // No image state
    return Container(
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
    );
  }
}