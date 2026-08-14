// lib/features/finance/screens/bills_list_screen.dart
// --- THIS IS THE FINAL, CLEANED FILE ---

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/screens/add_bill_screen.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/widgets/bill_card.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/core/utils/empty_states.dart';
import 'package:mv_app/core/utils/loading_messages.dart';

class BillsListScreen extends StatefulWidget {
  final BillCategory category;
  const BillsListScreen({super.key, required this.category});

  @override
  State<BillsListScreen> createState() => _BillsListScreenState();
}

class _BillsListScreenState extends State<BillsListScreen> {
  final FinanceService _financeService = FinanceService();
  final AuthService _authService = AuthService();
  final NumberFormat _currencyFormat =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  // --- Dialog for EDITING an existing category ---
  void _showEditCategoryDialog(BillCategory category) {
    final TextEditingController nameController =
        TextEditingController(text: category.name);
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Edit Category'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(labelText: 'Category Name'),
            autofocus: true,
          ),
          actions: [
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            TextButton(
              child: const Text('Update'),
              onPressed: () async {
                if (nameController.text.isNotEmpty) {
                  await _financeService.updateBillCategory(
                    categoryId: category.id,
                    newName: nameController.text,
                  );
                  // Pop the dialog
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                  // Pop the BillsListScreen to go back to home
                  // FIX: Use 'mounted' (from the State) not 'context.mounted'
                  if (mounted) {
                    Navigator.of(context).pop();
                  }
                }
              },
            ),
          ],
        );
      },
    );
  }

  // --- Dialog for DELETING a category ---
  void _showDeleteCategoryDialog(BillCategory category) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Are you sure?'),
          content: Text(
              'Do you want to delete the category "${category.name}"? This will not delete its bills, just hide the category.'),
          actions: [
            TextButton(
              child: const Text('No'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            TextButton(
              child: const Text('Yes, Delete'),
              onPressed: () async {
                await _financeService.deleteBillCategory(category.id);
                // Pop the dialog
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
                // Pop the BillsListScreen to go back to home
                // FIX: Use 'mounted' (from the State) not 'context.mounted'
                if (mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.name),
        actions: [
          StreamBuilder<String>(
            stream: _authService.getUserRoleStream(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox.shrink();
              }
              // ONLY Admin can edit/delete categories (not Member or Viewer)
              if (snapshot.hasData && snapshot.data == 'Admin') {
                return PopupMenuButton<String>(
                  tooltip: "Options",
                  onSelected: (value) {
                    if (value == 'edit') {
                      _showEditCategoryDialog(widget.category);
                    } else if (value == 'delete') {
                      _showDeleteCategoryDialog(widget.category);
                    }
                  },
                  itemBuilder: (BuildContext context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit Category'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete Category'),
                    ),
                  ],
                );
              }
              // Member, Viewer, or other roles: hide menu
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: StreamBuilder<List<BillModel>>(
              // FIX: Correct method name and parameters
              stream: _financeService.getBillsStream(
                  year: widget.category.year, categoryId: widget.category.id),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  // FIX: Removed the print() statement
                  return Center(child: Text('Error: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingIndicator();
                }
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return EmptyStates.noBillsInCategory;
                }

                final bills = snapshot.data!;
                // 1. Cash Spent (Paid from Fund)
                final double cashSpent = bills
                    .where((b) => !b.isReimbursement)
                    .fold(0.0, (sum, item) => sum + item.totalAmount);

                // 2. Pending Dues (Reimbursement Pending)
                final double pendingDues = bills
                    .where((b) => b.isReimbursement)
                    .fold(0.0, (sum, item) => sum + item.totalAmount);

                return Column(
                  children: [
                    // Summary card for the category
                    Card(
                      margin: const EdgeInsets.all(16),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Column(
                              children: [
                                Text(
                                  _currencyFormat.format(cashSpent),
                                  style: const TextStyle(
                                      fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green),
                                ),
                                const Text('Cash Spent'),
                              ],
                            ),
                            Container(height: 30, width: 1, color: Colors.grey), // Divider
                            Column(
                              children: [
                                Text(
                                  _currencyFormat.format(pendingDues),
                                  style: const TextStyle(
                                      fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red),
                                ),
                                const Text('Pending Dues'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    // List of bills
                    Expanded(
                      child: ListView.builder(
                        itemCount: bills.length,
                        itemBuilder: (context, index) {
                          final bill = bills[index];
                          return BillCard(
                            bill: bill,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => BillDetailsScreen(
                                    festivalBill: FestivalBillModel(
                                      id: bill.id,
                                      festivalId: widget.category.id,
                                      title: bill.title,
                                      totalAmount: bill.totalAmount,
                                      description: bill.description,
                                      receiptDate: bill.receiptDate,
                                      receiptUrl: bill.receiptUrl,
                                      storagePath: bill.storagePath,
                                      year: bill.year,
                                      createdBy: bill.createdBy,
                                      isDeleted: bill.isDeleted,
                                      createdAt: DateTime.now(),
                                      updatedAt: DateTime.now(),
                                      paidBy: '',
                                    ),
                                    isReadOnly: false,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
      floatingActionButton: StreamBuilder<String>(
        stream: _authService.getUserRoleStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          // If role is Viewer, hide the button
          if (snapshot.hasData && snapshot.data == 'Viewer') {
            return const SizedBox.shrink();
          }
          // Otherwise, show the original button
          return FloatingActionButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AddBillScreen(
                    festival: FestivalModel(
                      id: widget.category.id,
                      name: widget.category.name,
                      year: widget.category.year,
                      type: 'simple',
                      startDate: DateTime.now(),
                      endDate: DateTime.now(),
                      createdBy: '',
                      createdAt: DateTime.now(),
                    ),
                  ),
                ),
              );
            },
            child: const Icon(Icons.add),
          );
        },
      ),
    );
  }
}