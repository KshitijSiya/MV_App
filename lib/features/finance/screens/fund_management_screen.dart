// lib/features/finance/screens/fund_management_screen.dart
// --- THIS IS THE FULL, UPDATED FILE ---

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:uuid/uuid.dart';

class FundManagementScreen extends StatefulWidget {
  const FundManagementScreen({super.key});

  @override
  State<FundManagementScreen> createState() => _FundManagementScreenState();
}

class _FundManagementScreenState extends State<FundManagementScreen> {
  final FinanceService _financeService = FinanceService();
  final AuthService _authService = AuthService();
  final int _currentYear = DateTime.now().year;

  // Dialog for adding a new fund
  Future<void> _showAddFundDialog() async {
    // Variables are now defined INSIDE the dialog
    final formKey = GlobalKey<FormState>();
    final amountController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    bool isLoading = false;

    // Date picker helper inside the dialog
    void selectDate(BuildContext context, StateSetter setDialogState) async {
      final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: selectedDate,
        firstDate: DateTime(2000),
        lastDate: DateTime(2101),
      );
      if (picked != null && picked != selectedDate) {
        setDialogState(() {
          selectedDate = picked;
        });
      }
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add New Fund'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: amountController,
                      decoration: const InputDecoration(
                        labelText: 'Amount (₹)',
                        prefixText: '₹ ',
                      ),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an amount';
                        }
                        if (double.tryParse(value) == null) {
                          return 'Please enter a valid number';
                        }
                        return null;
                      },
                    ),
                    // "Received From" field is removed
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Date: ${DateFormat('dd/MM/yyyy').format(selectedDate)}',
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.calendar_month),
                          onPressed: () => selectDate(context, setDialogState),
                        ),
                      ],
                    ),
                  ],
                ),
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
                          if (formKey.currentState!.validate()) {
                            // Get current user
                            final currentUser = _authService.getCurrentUser();
                            if (currentUser == null) {
                              if (mounted) {
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Error: Not logged in.')),
                                );
                              }
                              return;
                            }

                            // Set loading state
                            setDialogState(() {
                              isLoading = true;
                            });

                            // Create new fund model
                            final newFund = FundModel(
                              id: const Uuid().v4(),
                              amount:
                                  double.tryParse(amountController.text) ?? 0.0,
                              dateReceived: selectedDate,
                              year: selectedDate.year,
                              createdBy: currentUser.uid, // Fixed
                            );
                            await _financeService.addFund(fund: newFund);

                            // Pop dialog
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

  // Dialog for confirming deletion
  Future<void> _showDeleteConfirmDialog(FundModel fund) async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Are you sure?'),
        content: Text(
            'Do you want to delete the fund of ₹${fund.amount.toStringAsFixed(2)}?'),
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
                await _financeService.deleteFund(fund.id);

                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Fund deleted.')),
                );
              } catch (e) {
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error deleting fund: $e')),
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
        title: Text('Fund Management $_currentYear'),
      ),
      body: StreamBuilder<List<FundModel>>(
        stream: _financeService.getFundsStream(_currentYear),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            print('!!! FUND_MANAGEMENT_SCREEN ERROR: ${snapshot.error}');
            return Center(child: Text('Error loading funds: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('No funds added for this year.'));
          }

          final funds = snapshot.data!;

          return ListView.builder(
            itemCount: funds.length,
            itemBuilder: (context, index) {
              final fund = funds[index];
              return ListTile(
                // --- MODIFIED ---
                title: Text('₹${fund.amount.toStringAsFixed(0)}'),
                subtitle: Text(DateFormat.yMMMMd().format(fund.dateReceived)),
                // --- MODIFIED: Replaced Row with PopupMenuButton ---
                trailing: PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'delete') {
                      _showDeleteConfirmDialog(fund);
                    }
                  },
                  itemBuilder: (BuildContext context) => [
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddFundDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}