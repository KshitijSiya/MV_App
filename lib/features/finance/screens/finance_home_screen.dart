// lib/features/finance/screens/finance_home_screen.dart
// --- FULL FILE: CASH BOX LOGIC UPDATE ---

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';
import 'package:mv_app/features/finance/screens/bills_list_screen.dart';
import 'package:mv_app/features/finance/screens/fund_management_screen.dart';
import 'package:mv_app/features/more/screens/profile_screen.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/core/utils/empty_states.dart';
import 'package:mv_app/core/utils/loading_messages.dart';

class FinanceHomeScreen extends StatefulWidget {
  const FinanceHomeScreen({super.key});

  @override
  State<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends State<FinanceHomeScreen> {
  final FinanceService _financeService = FinanceService();
  final AuthService _authService = AuthService();
  final int _currentYear = DateTime.now().year;
  final NumberFormat _currencyFormat =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  // --- UPDATED SUMMARY CARD (Shows 4 Metrics) ---
  Widget _buildSummaryCard(BuildContext context, double totalFunds,
      double cashSpent, double pendingDues) {
    
    // CASH BOX LOGIC: Balance is money in box minus money physically taken out.
    // Pending dues are liabilities, they haven't left the box yet.
    final double currentBalance = totalFunds - cashSpent;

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
          child: Column(
            children: [
              // Row 1: The "Asset" Numbers (Funds & Cash in Hand)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildSummaryColumn(
                    context, 
                    _currencyFormat.format(totalFunds), 
                    'Total Funds'
                  ),
                  _buildSummaryColumn(
                    context, 
                    _currencyFormat.format(currentBalance), 
                    'Cash Balance',
                    isBalance: true
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),
              
              // Row 2: The "Expense/Liability" Numbers
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // Actual cash gone
                  _buildSummaryColumn(
                    context, 
                    _currencyFormat.format(cashSpent), 
                    'Cash Spent'
                  ),
                  // Debt/Liabilities
                  _buildSummaryColumn(
                    context, 
                    _currencyFormat.format(pendingDues), 
                    'To Be Paid', 
                    isColorRed: true
                  ),
                ],
              ),
            ],
          ),
        ),
      )
    );
  }

  Widget _buildSummaryColumn(BuildContext context, String amount, String label,
      {bool isBalance = false, bool isColorRed = false}) {
    final theme = Theme.of(context);
    
    // Determine Color
    Color amountColor = theme.colorScheme.onSurface; // Default text color

    if (isBalance) {
      final double balanceValue =
          double.tryParse(amount.replaceAll(RegExp(r'[₹,]'), '')) ?? 0;
      amountColor = balanceValue >= 0 ? Colors.green : Colors.red;
    } else if (isColorRed) {
      amountColor = Colors.red;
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
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  // --- Dialog for ADDING a new category ---
  void _showAddCategoryDialog() {
    final TextEditingController nameController = TextEditingController();
    bool isLoading = false;
    final currentUser = _authService.getCurrentUser();
    
    if (currentUser == null) return;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('New Festival/Category'),
              content: TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Category Name'),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          if (nameController.text.isNotEmpty) {
                            setDialogState(() {
                              isLoading = true;
                            });

                            await _financeService.addBillCategory(
                              year: _currentYear,
                              categoryName: nameController.text,
                              createdBy: currentUser.uid,
                            );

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Finance Overview $_currentYear'),
        actions: [
          StreamBuilder<UserModel?>(
            stream: _authService.getCurrentUserStream(),
            builder: (context, snapshot) {
              final userModel = snapshot.data;
              if (userModel == null) return const SizedBox.shrink();
              
              return Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: IconButton(
                  tooltip: 'Profile & Settings',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ProfileScreen(),
                      ),
                    );
                  },
                  icon: CircleAvatar(
                    radius: 16,
                    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    child: Text(
                      userModel.username.isNotEmpty ? userModel.username[0].toUpperCase() : 'U',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              );
            }
          ),
        ],
      ),
      body: Column(
          children: [
            // 1. Summary Card with Nested Streams
            StreamBuilder<List<FundModel>>(
              stream: _financeService.getFundsStream(_currentYear),
              builder: (context, fundSnapshot) {
                if (fundSnapshot.hasError) {
                  return const Center(child: Text('Error loading funds'));
                }

                final double totalFunds = (fundSnapshot.data ?? [])
                    .fold(0.0, (sum, item) => sum + item.amount);

                return StreamBuilder<List<BillModel>>(
                  stream: _financeService.getAllBillsStream(_currentYear),
                  builder: (context, billSnapshot) {
                    if (billSnapshot.hasError) {
                      return const Center(
                          child: Text('Error loading bills. Check Index.'));
                    }

                    // --- NEW MATH LOGIC ---
                    final bills = billSnapshot.data ?? [];

                    // 1. Cash Spent: Only bills marked "Paid from Fund" (Green)
                    final double cashSpent = bills
                        .where((b) => !b.isReimbursement)
                        .fold(0.0, (sum, item) => sum + item.totalAmount);

                    // 2. Pending: Only bills marked "Reimbursement Pending" (Red)
                    final double pendingDues = bills
                        .where((b) => b.isReimbursement)
                        .fold(0.0, (sum, item) => sum + item.totalAmount);

                    if (fundSnapshot.connectionState == ConnectionState.waiting ||
                        billSnapshot.connectionState == ConnectionState.waiting) {
                      return _buildSummaryCard(context, 0, 0, 0);
                    }

                    return _buildSummaryCard(context, totalFunds, cashSpent, pendingDues);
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
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const LoadingIndicator();
                  }
                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return EmptyStates.noCategoriesThisYear;
                  }

                  final categories = snapshot.data!;
                  return ListView.builder(
                    itemCount: categories.length,
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: ListTile(
                          title: Text(category.name),
                          trailing: const Icon(Icons.chevron_right),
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
                    },
                  );
                },
              ),
            ),
          ],
        ),
      floatingActionButton: StreamBuilder<String>(
        stream: _authService.getUserRoleStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          // Only show FAB if user is Admin
          if (snapshot.hasData && snapshot.data == 'Admin') {
            return FloatingActionButton(
              onPressed: () {
                _showAddCategoryDialog();
              },
              child: const Icon(Icons.add),
            );
          }
          // Hide for Viewers and Members
          return const SizedBox.shrink();
        },
      ),
    );
  }
}