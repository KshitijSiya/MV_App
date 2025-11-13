// lib/features/finance/screens/finance_home_screen.dart
// --- THIS IS THE FULL, UPDATED FILE ---

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';
import 'package:mv_app/features/finance/screens/bills_list_screen.dart';
import 'package:mv_app/features/finance/screens/fund_management_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

class FinanceHomeScreen extends StatefulWidget {
  const FinanceHomeScreen({super.key});

  @override
  State<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends State<FinanceHomeScreen> {
  final FinanceService _financeService = FinanceService();
  final int _currentYear = DateTime.now().year;
  final NumberFormat _currencyFormat =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  // Helper widget to build the summary card
  Widget _buildSummaryCard(double totalFunds, double totalSpent) {
    final double balance = totalFunds - totalSpent;

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const FundManagementScreen(),
          ),
        );
      },
      child: Card(
        margin: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildSummaryColumn(
                  _currencyFormat.format(totalFunds), 'Total Funds'),
              _buildSummaryColumn(
                  _currencyFormat.format(totalSpent), 'Spent'),
              _buildSummaryColumn(
                  _currencyFormat.format(balance), 'Balance', isBalance: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryColumn(String amount, String label,
      {bool isBalance = false}) {
    // Make balance green or red
    Color amountColor = isBalance
        ? (double.tryParse(amount.replaceAll(RegExp(r'[₹,]'), '')) ?? 0) >= 0
            ? Colors.green
            : Colors.red
        : Colors.black;

    return Column(
      children: [
        Text(
          amount,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: amountColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(label),
      ],
    );
  }

  // --- Dialog for ADDING a new category ---
  void _showAddCategoryDialog() {
    final TextEditingController nameController = TextEditingController();
    bool _isLoading = false; // For the loading state

    showDialog(
      context: context,
      // Use StatefulBuilder to manage the dialog's own state
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('New Festival/Category'),
              content: TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Category Name'),
                autofocus: true,
              ),
              actions: [
                TextButton(
                  // Disable button while loading
                  onPressed: _isLoading ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  // Show loading spinner or text
                  onPressed: _isLoading
                      ? null
                      : () async {
                          if (nameController.text.isNotEmpty) {
                            // 1. Set loading state
                            setDialogState(() {
                              _isLoading = true;
                            });

                            // 2. Do the work
                            await _financeService.addBillCategory(
                              year: _currentYear,
                              categoryName: nameController.text,
                            );

                            // 3. Pop the dialog (check if mounted)
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                          }
                        },
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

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
                  Navigator.of(ctx).pop();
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
                Navigator.of(ctx).pop();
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
        // --- FIX 1: ADDED THIS LINE TO REMOVE THE ICON ---
        automaticallyImplyLeading: false,
        // --- END FIX 1 ---
        title: Text('Finance Overview $_currentYear'),
        actions: [
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            onPressed: () {
              // TODO: Implement navigation to archive years
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Summary Card - Now with real data!
          StreamBuilder<List<FundModel>>(
            stream: _financeService.getFundsStream(_currentYear),
            builder: (context, fundSnapshot) {
              if (fundSnapshot.hasError) {
                print('!!! FUNDS STREAM ERROR: ${fundSnapshot.error}');
                return const Center(child: Text('Error loading funds'));
              }

              // Calculate Total Funds
              final double totalFunds = (fundSnapshot.data ?? [])
                  .fold(0.0, (sum, item) => sum + item.amount);

              // Now, get Total Expenses
              return StreamBuilder<List<BillModel>>(
                stream: _financeService.getAllBillsStream(_currentYear),
                builder: (context, billSnapshot) {
                  if (billSnapshot.hasError) {
                    print('!!! ALL BILLS STREAM ERROR: ${billSnapshot.error}');
                    return const Center(
                        child: Text(
                            'Error loading bills. Check Firebase index.'));
                  }

                  // Calculate Total Spent
                  final double totalSpent = (billSnapshot.data ?? [])
                      .fold(0.0, (sum, item) => sum + item.totalAmount);

                  // Show loading state on the card itself
                  if (fundSnapshot.connectionState == ConnectionState.waiting ||
                      billSnapshot.connectionState == ConnectionState.waiting) {
                    return _buildSummaryCard(0, 0); // Show 0s while loading
                  }

                  // Return the final, fully-calculated card
                  return _buildSummaryCard(totalFunds, totalSpent);
                },
              );
            },
          ),

          // 2. Divider
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0),
            child: Divider(),
          ),
          const Text(
            'Festival Expenses',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          // 3. Categories List
          Expanded(
            child: StreamBuilder<List<BillCategory>>(
              stream: _financeService.getBillCategoriesStream(_currentYear),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  print('!!! CATEGORIES STREAM ERROR: ${snapshot.error}');
                  return Center(child: Text('Error: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(
                    child: Text('No festival categories found for this year.'),
                  );
                }

                final categories = snapshot.data!;
                return ListView.builder(
                  itemCount: categories.length,
                  itemBuilder: (context, index) {
                    final category = categories[index];

                    // --- FIX 2: REPLACED ListTile WITH Stack/ListTile ---
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: Stack(
                        children: [
                          // We add padding to the ListTile so the title doesn't go under the button
                          Padding(
                            padding:
                                const EdgeInsets.only(right: 40.0), // Space for the button
                            child: ListTile(
                              title: Text(category.name),
                              // Removed the trailing arrow icon
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => BillsListScreen(
                                      category: category,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert,
                                  color: Colors.grey),
                              onSelected: (value) {
                                if (value == 'edit') {
                                  _showEditCategoryDialog(category);
                                } else if (value == 'delete') {
                                  _showDeleteCategoryDialog(category);
                                }
                              },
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
                          ),
                        ],
                      ),
                    );
                    // --- END FIX 2 ---
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          _showAddCategoryDialog();
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}