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
  Widget _buildSummaryCard(BuildContext context, double totalFunds, double totalSpent) {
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
                  context, _currencyFormat.format(totalFunds), 'Total Funds'),
              _buildSummaryColumn(
                  context, _currencyFormat.format(totalSpent), 'Spent'),
              _buildSummaryColumn(
                  context, _currencyFormat.format(balance), 'Balance', isBalance: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryColumn(BuildContext context, String amount, String label,
      {bool isBalance = false}) {
    final theme = Theme.of(context);
    
    // Use theme-aware colors. 'onSurface' is black in light mode and white in dark mode.
    Color amountColor;

    if (isBalance) {
      final double balanceValue =
          double.tryParse(amount.replaceAll(RegExp(r'[₹,]'), '')) ?? 0;
      amountColor = balanceValue >= 0 ? Colors.green : Colors.red;
    } else {
      amountColor = theme.colorScheme.onSurface; // This fixes the black text
    }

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
        Text(
          label,
          // Use the secondary text color from the theme
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  // --- Dialog for ADDING a new category ---
  void _showAddCategoryDialog() {
    final TextEditingController nameController = TextEditingController();
    bool isLoading = false; // For the loading state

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
                  onPressed: isLoading ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  // Show loading spinner or text
                  onPressed: isLoading
                      ? null
                      : () async {
                          if (nameController.text.isNotEmpty) {
                            // 1. Set loading state
                            setDialogState(() {
                              isLoading = true;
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
                  child: isLoading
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

  // NOTE: Edit and Delete dialogs have been removed from this file.

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // This line removes the stray icon
        automaticallyImplyLeading: false,
        title: Text('Finance Overview $_currentYear'),
      ),
      body: Column(
        children: [
          // 1. Summary Card
          StreamBuilder<List<FundModel>>(
            stream: _financeService.getFundsStream(_currentYear),
            builder: (context, fundSnapshot) {
              if (fundSnapshot.hasError) {
                print('!!! FUNDS STREAM ERROR: ${fundSnapshot.error}');
                return const Center(child: Text('Error loading funds'));
              }

              final double totalFunds = (fundSnapshot.data ?? [])
                  .fold(0.0, (sum, item) => sum + item.amount);

              return StreamBuilder<List<BillModel>>(
                stream: _financeService.getAllBillsStream(_currentYear),
                builder: (context, billSnapshot) {
                  if (billSnapshot.hasError) {
                    print('!!! ALL BILLS STREAM ERROR: ${billSnapshot.error}');
                    return const Center(
                        child: Text(
                            'Error loading bills. Check Firebase index.'));
                  }

                  final double totalSpent = (billSnapshot.data ?? [])
                      .fold(0.0, (sum, item) => sum + item.totalAmount);

                  if (fundSnapshot.connectionState == ConnectionState.waiting ||
                      billSnapshot.connectionState == ConnectionState.waiting) {
                    return _buildSummaryCard(context, 0, 0); // Show 0s while loading
                  }

                  return _buildSummaryCard(context, totalFunds, totalSpent);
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

                    // --- 
                    // FIX: Reverted to a simple Card + ListTile.
                    // The Stack, Positioned, and PopupMenuButton are GONE.
                    // ---
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: ListTile(
                        title: Text(category.name),
                        trailing: const Icon(Icons.chevron_right), // Simple arrow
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
                    );
                    // --- END OF FIX ---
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