// lib/features/finance/screens/bill_details_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/screens/edit_bill_screen.dart';
import 'package:mv_app/features/finance/screens/bill_log_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/finance/services/storage_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/features/finance/utils/amount_input_formatter.dart';

class BillDetailsScreen extends StatelessWidget {
  final FestivalBillModel festivalBill;
  final bool isReadOnly;

  const BillDetailsScreen({
    super.key,
    required this.festivalBill,
    required this.isReadOnly,
  });

  void _onMenuSelected(String value, BuildContext context) {
    switch (value) {
      case 'edit':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => EditBillScreen(
              festivalBill: festivalBill,
            ),
          ),
        );
        break;
      case 'delete':
        _showDeleteConfirmDialog(context);
        break;
      case 'log':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => BillLogScreen(
              festivalId: festivalBill.festivalId,
              billId: festivalBill.id,
              billTitle: festivalBill.title,
            ),
          ),
        );
        break;
    }
  }

  Future<void> _showDeleteConfirmDialog(BuildContext context) async {
    final authService = AuthService();
    final currentUser = authService.getCurrentUser();
    final userService = UserService();
    
    if (currentUser == null) return;
    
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
                final username = await userService.getUsernameByUid(currentUser.uid) ?? 'Unknown';
                
                await FinanceService().deleteFestivalBill(
                  festivalId: festivalBill.festivalId,
                  billId: festivalBill.id,
                  deletedBy: currentUser.uid,
                  deletedByUsername: username,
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
    final currentUser = authService.getCurrentUser();

    return Scaffold(
      appBar: AppBar(
        title: Text(festivalBill.title),
        actions: [
          StreamBuilder<String>(
            stream: authService.getUserRoleStream(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox.shrink();
              }
              
              final role = snapshot.data ?? 'Viewer';
              final canEdit = !isReadOnly && PermissionService.canEditBill(
                bill: festivalBill,
                currentUserUid: currentUser?.uid ?? '',
                currentUserRole: role,
              );
              final canDelete = !isReadOnly && PermissionService.canDeleteBill(
                bill: festivalBill,
                currentUserUid: currentUser?.uid ?? '',
                currentUserRole: role,
              );

              return PopupMenuButton<String>(
                onSelected: (value) => _onMenuSelected(value, context),
                itemBuilder: (BuildContext context) {
                  final items = <PopupMenuItem<String>>[];
                  
                  if (canEdit) {
                    items.add(
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit'),
                      ),
                    );
                  }
                  
                  if (canDelete) {
                    items.add(
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    );
                  }
                  
                  items.add(
                    const PopupMenuItem(
                      value: 'log',
                      child: Text('View Log'),
                    ),
                  );
                  
                  return items;
                },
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
            FutureBuilder<String>(
              future: UserService().getUsernameByUid(festivalBill.createdBy),
              builder: (context, snapshot) {
                final username = snapshot.data ?? 'Unknown';
                return ListTile(
                  leading: const Icon(Icons.person, color: Colors.purple),
                  title: Text('Added by: $username'),
                  subtitle: Text(
                    DateFormat('MMM d, yyyy h:mm a').format(festivalBill.createdAt),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.calendar_today, color: Colors.blue),
              title: Text(DateFormat.yMMMd().format(festivalBill.receiptDate)),
              subtitle: const Text('Date of Bill'),
            ),
            ListTile(
              leading: const Icon(Icons.currency_rupee, color: Colors.green),
              title: Text(
                formatAmountInIndian(festivalBill.totalAmount),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text('Total Amount'),
            ),
            
            if (festivalBill.paidBy != null && festivalBill.paidBy!.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.person, color: Colors.purple),
                title: Text(festivalBill.paidBy!),
                subtitle: const Text('Paid By'),
              ),

            ListTile(
              leading: Icon(
                festivalBill.isReimbursement ? Icons.warning : Icons.check_circle,
                color: festivalBill.isReimbursement ? Colors.red : Colors.green,
              ),
              title: Text(
                festivalBill.isReimbursement ? 'Reimbursement Pending' : 'Paid from Fund',
                style: TextStyle(
                  color: festivalBill.isReimbursement ? Colors.red : Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text('Payment Status'),
            ),

            if (festivalBill.description.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.description, color: Colors.orange),
                title: const Text('Description'),
                subtitle: Text(festivalBill.description),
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
            
            _buildReceiptImage(festivalBill, context),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiptImage(FestivalBillModel bill, BuildContext context) {
    final String? rawDisplayUrl = bill.receiptUrl ?? bill.imageUrl;
    final String? displayUrl = rawDisplayUrl == null
        ? null
        : StorageService.getOptimizedImageUrl(rawDisplayUrl, maxWidth: 1600);
    
    if (displayUrl != null && displayUrl.isNotEmpty) {
      return GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => FullscreenImageScreen(imageUrl: displayUrl),
            ),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Hero(
            tag: 'receipt_image',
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
          ),
        ),
      );
    }
    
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

class FullscreenImageScreen extends StatelessWidget {
  final String imageUrl;

  const FullscreenImageScreen({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true,
          boundaryMargin: const EdgeInsets.all(20),
          minScale: 0.5,
          maxScale: 4.0,
          child: Image.network(
            imageUrl,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
      ),
    );
  }
}