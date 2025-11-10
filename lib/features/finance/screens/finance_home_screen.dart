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

  Widget _buildSummaryColumn(String amount, String label, {bool isBalance = false}) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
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
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: ListTile(
                        title: Text(category.name),
                        trailing: const Icon(Icons.arrow_forward_ios),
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
    );
  }
}