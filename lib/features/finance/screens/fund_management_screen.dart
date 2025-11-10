// lib/features/finance/screens/fund_management_screen.dart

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

  // Form controllers for the "Add Fund" dialog
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  DateTime? _selectedDate;

  // --- Show Add Fund Dialog ---
  void _showAddFundDialog() {
    // Reset fields for the dialog
    _nameController.clear();
    _amountController.clear();
    _selectedDate = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) {
        // Use a StatefulBuilder to allow the dialog's date to update
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Fund'),
              content: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Received From Field
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(labelText: 'Received From'),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a name.';
                        }
                        return null;
                      },
                    ),
                    // Amount Field
                    TextFormField(
                      controller: _amountController,
                      decoration: const InputDecoration(labelText: 'Amount (₹)'),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || double.tryParse(value) == null) {
                          return 'Please enter a valid amount.';
                        }
                        return null;
                      },
                    ),
                    // Date Picker
                    Padding(
                      padding: const EdgeInsets.only(top: 16.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Date: ${DateFormat.yMd().format(_selectedDate!)}',
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.calendar_today),
                            onPressed: () async {
                              final pickedDate = await showDatePicker(
                                context: context,
                                initialDate: _selectedDate!,
                                firstDate: DateTime(_currentYear),
                                lastDate: DateTime.now(),
                              );
                              if (pickedDate != null) {
                                setDialogState(() {
                                  _selectedDate = pickedDate;
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => _submitFund(ctx),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // --- Submit Fund Logic ---
  void _submitFund(BuildContext dialogContext) async {
    if (_formKey.currentState!.validate()) {
      final currentUser = _authService.getCurrentUser();
      if (currentUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: Not logged in.')),
        );
        return;
      }

      final newFund = FundModel(
        id: const Uuid().v4(),
        receivedFrom: _nameController.text,
        amount: double.parse(_amountController.text),
        dateReceived: _selectedDate!,
        createdBy: currentUser.uid,
        year: _currentYear,
      );

      try {
        await _financeService.addFund(fund: newFund);
        if (dialogContext.mounted) {
          Navigator.of(dialogContext).pop(); // Close the dialog
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to save fund: $e')),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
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
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(
              child: Text('No funds received yet. Tap "+" to add one.'),
            );
          }

          final funds = snapshot.data!;

          return ListView.builder(
            itemCount: funds.length,
            itemBuilder: (context, index) {
              final fund = funds[index];
              return ListTile(
                title: Text(fund.receivedFrom),
                subtitle: Text(DateFormat.yMMMMd().format(fund.dateReceived)),
                trailing: Text(
                  '₹${fund.amount.toStringAsFixed(0)}',
                  style: const TextStyle(
                    color: Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                // TODO: Add onTap for Edit/Delete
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