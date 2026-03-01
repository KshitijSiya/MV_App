// lib/features/finance/screens/fund_management_screen.dart
// --- FULL, UPDATED FILE ---

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/finance/models/fund_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/models/bill_category_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/finance/utils/amount_input_formatter.dart';
import 'package:mv_app/features/auth/services/user_service.dart';
import 'package:mv_app/core/utils/empty_states.dart';
import 'package:mv_app/core/utils/loading_messages.dart';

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
    final formKey = GlobalKey<FormState>();
    final amountController = TextEditingController();
    final receivedFromController = TextEditingController();
    final handledByController = TextEditingController();
    
    String? selectedCategory; // Store selected category
    DateTime selectedDate = DateTime.now();
    bool isLoading = false;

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
                      keyboardType: TextInputType.number,
                      inputFormatters: [AmountInputFormatter()],
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an amount';
                        }
                        if (int.tryParse(value) == null) {
                          return 'Please enter valid digits only';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    
                    // Cleaned up Text Fields (No "e.g.", No "Compulsory" text)
                    TextFormField(
                      controller: receivedFromController,
                      decoration: const InputDecoration(
                        labelText: 'Received From',
                      ),
                      validator: (val) =>
                          val == null || val.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: handledByController,
                      decoration: const InputDecoration(
                        labelText: 'Handled By',
                      ),
                      validator: (val) =>
                          val == null || val.isEmpty ? 'Required' : null,
                    ),

                    const SizedBox(height: 16),
                    // Category Dropdown (Compulsory + Stream)
                    StreamBuilder<List<BillCategory>>(
                      stream: _financeService.getBillCategoriesStream(_currentYear),
                      builder: (context, snapshot) {
                        final categories = snapshot.data ?? [];
                        // Create unique list + Extras
                        final List<String> dropdownItems = categories.map((e) => e.name).toSet().toList();
                        dropdownItems.add('Extras'); 

                        return DropdownButtonFormField<String>(
                          decoration: const InputDecoration(labelText: 'Category'),
                          value: selectedCategory,
                          items: dropdownItems.map((String value) {
                            return DropdownMenuItem<String>(
                              value: value,
                              child: Text(value),
                            );
                          }).toList(),
                          onChanged: (newValue) {
                            setDialogState(() {
                              selectedCategory = newValue;
                            });
                          },
                          // Validation makes it compulsory
                          validator: (val) => val == null || val.isEmpty ? 'Please select a category' : null,
                        );
                      },
                    ),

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

                            setDialogState(() {
                              isLoading = true;
                            });

                            final newFund = FundModel(
                              id: '', // Will be generated by FinanceService
                              amount: int.parse(amountController.text),
                              dateReceived: selectedDate,
                              year: selectedDate.year,
                              createdBy: currentUser.uid,
                              createdAt: DateTime.now(),
                              updatedAt: DateTime.now(),
                              lastEditedBy: null,
                              receivedFrom: receivedFromController.text,
                              handledBy: handledByController.text,
                              category: selectedCategory,
                            );
                            
                            // Save using FinanceService
                            await _financeService.addFund(fund: newFund);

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
    final authService = AuthService();
    final currentUser = authService.getCurrentUser();
    final userService = UserService();
    
    if (currentUser == null) return;

    // Check permission before showing dialog
    final role = await authService.getUserRoleStream().first;
    final canDelete = PermissionService.canDeleteFund(
      fund: fund,
      currentUserUid: currentUser.uid,
      currentUserRole: role,
    );

    if (!canDelete) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot delete funds after 5 minutes. Only creators can delete within the time window.'),
        ),
      );
      return;
    }
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Are you sure?'),
        content: Text(
            'Do you want to delete the fund of ₹${formatAmountInIndian(fund.amount).replaceAll('₹', '')}?'),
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

  // --- CHART WIDGET HELPER ---
  Widget _buildBudgetChart(
      double totalFunds, double cashSpent, double pendingDues) {
    
    // We calculate "Used" just for the ratio bars
    double totalUsed = cashSpent + pendingDues;
    
    // Prevent division by zero
    double maxVal = (totalFunds > totalUsed) ? totalFunds : totalUsed;
    if (maxVal == 0) maxVal = 1;

    // Calculate Ratios for Bar 1 (Capacity)
    double fundsFactor = totalFunds / maxVal;

    // Calculate Ratios for Bar 2 (Usage Composition)
    double spentFactor = cashSpent / maxVal;
    double pendingFactor = pendingDues / maxVal;
    // Balance fills the rest if funds > used
    double balanceFactor = (totalFunds - totalUsed) / maxVal;
    if (balanceFactor < 0) balanceFactor = 0;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Budget Health',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),

          // Bar 1: Total Capacity (Green Theme)
          Row(
            children: [
              SizedBox(
                  width: 80,
                  child: Text('Total Funds',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12))),
              Expanded(
                child: Stack(
                  children: [
                    // Background rail
                    Container(
                        height: 12,
                        decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(6))),
                    // Fill
                    FractionallySizedBox(
                      widthFactor: fundsFactor.clamp(0.0, 1.0),
                      child: Container(
                          height: 12,
                          decoration: BoxDecoration(
                              color: const Color(0xFF006A71),
                              borderRadius: BorderRadius.circular(6))),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                  width: 60,
                  child: Text(formatAmountInIndian(totalFunds.toInt()),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.end)),
            ],
          ),

          const SizedBox(height: 12),

          // Bar 2: Usage Composition (Stacked: Blue + Red + Green)
          Row(
            children: [
              SizedBox(
                  width: 80,
                  child: Text('Usage',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12))),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    children: [
                      // 1. Spent (Blue)
                      if (spentFactor > 0)
                        Flexible(
                            flex: (spentFactor * 100).toInt(),
                            child: Container(height: 12, color: Colors.blue)),
                      // 2. Pending (Red)
                      if (pendingFactor > 0)
                        Flexible(
                            flex: (pendingFactor * 100).toInt(),
                            child: Container(height: 12, color: Colors.red)),
                      // 3. Balance (Light Green) - Shows remaining capacity
                      if (balanceFactor > 0)
                        Flexible(
                            flex: (balanceFactor * 100).toInt(),
                            child: Container(
                                height: 12, color: Colors.greenAccent[400])),
                      // Spacer if bar is smaller than max width
                      if ((1.0 - spentFactor - pendingFactor - balanceFactor) >
                          0.01)
                        Spacer(
                            flex: ((1.0 -
                                    spentFactor -
                                    pendingFactor -
                                    balanceFactor) *
                                    100)
                                .toInt()),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                  width: 60,
                  child: Text(
                      formatAmountInIndian((totalFunds - cashSpent).toInt()),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface),
                      textAlign: TextAlign.end)),
            ],
          ),

          // Legend
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _legendItem(Colors.blue, 'Spent'),
              const SizedBox(width: 12),
              _legendItem(Colors.red, 'Pending'),
              const SizedBox(width: 12),
              _legendItem(Colors.greenAccent[400]!, 'Balance'),
            ],
          )
        ],
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(children: [
      Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 10)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Fund Management $_currentYear'),
      ),
      // --- NESTED STREAMS FOR CHART DATA ---
      body: RefreshIndicator(
        onRefresh: () async {
          // Trigger rebuild by calling setState
          setState(() {});
        },
        child: StreamBuilder<List<FundModel>>(
          stream: _financeService.getFundsStream(_currentYear),
          builder: (context, fundSnapshot) {
            if (fundSnapshot.connectionState == ConnectionState.waiting) {
              return const LoadingIndicator();
            }
            if (fundSnapshot.hasError) {
              return Center(child: Text('Error: ${fundSnapshot.error}'));
            }

            final funds = fundSnapshot.data ?? [];
            final double totalFunds =
                funds.fold(0.0, (sum, item) => sum + item.amount);

            // Inner Stream: Bills (Required to calculate Usage for chart)
            return StreamBuilder<List<BillModel>>(
                stream: _financeService.getAllBillsStream(_currentYear),
                builder: (context, billSnapshot) {
                  final bills = billSnapshot.data ?? [];

                  // Calculate for Chart
                  final double cashSpent = bills
                      .where((b) => !b.isReimbursement)
                      .fold(0.0, (sum, item) => sum + item.totalAmount);
                  final double pendingDues = bills
                      .where((b) => b.isReimbursement)
                      .fold(0.0, (sum, item) => sum + item.totalAmount);

                  return Column(
                    children: [
                      // 1. The New Budget Chart
                      _buildBudgetChart(totalFunds, cashSpent, pendingDues),

                      // 2. The List of Funds
                      Expanded(
                        child: funds.isEmpty
                            ? EmptyStates.noFunds
                            : ListView.builder(
                                itemCount: funds.length,
                                itemBuilder: (context, index) {
                                  final fund = funds[index];
                                  return ListTile(
                                    // CHANGED: Title shows Amount + Category Pill
                                    title: Row(
                                      children: [
                                        Text(
                                            formatAmountInIndian(fund.amount),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold)),
                                        const SizedBox(width: 8),
                                        if (fund.category != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              fund.category!,
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onPrimaryContainer),
                                            ),
                                          ),
                                      ],
                                    ),
                                    // CHANGED: Subtitle format with "Added by" tag
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('From: ${fund.receivedFrom}',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w500)),
                                        Text(
                                          '${DateFormat.yMMMd().format(fund.dateReceived)} • Handled by: ${fund.handledBy}',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600]),
                                        ),
                                        // Added by tag with username and timestamp
                                        FutureBuilder<String>(
                                          future: UserService().getUsernameByUid(fund.createdBy),
                                          builder: (context, snapshot) {
                                            if (snapshot.connectionState == ConnectionState.waiting) {
                                              return Text(
                                                'Added by: ...',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.grey[500],
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              );
                                            }
                                            final username = snapshot.data ?? 'Unknown';
                                            final dateTimeStr = DateFormat('MMM dd, yyyy • h:mm a').format(fund.createdAt);
                                            return Text(
                                              'Added by: $username on $dateTimeStr',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey[500],
                                                fontStyle: FontStyle.italic,
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    trailing: StreamBuilder<String>(
                                      stream: _authService.getUserRoleStream(),
                                      builder: (context, snapshot) {
                                        if (snapshot.connectionState == ConnectionState.waiting) {
                                          return const SizedBox.shrink();
                                        }

                                        final currentUser = _authService.getCurrentUser();
                                        final role = snapshot.data ?? 'Viewer';
                                        
                                        // Check: Can user delete this fund?
                                        final canDelete = PermissionService.canDeleteFund(
                                          fund: fund,
                                          currentUserUid: currentUser?.uid ?? '',
                                          currentUserRole: role,
                                        );

                                        // If Viewer OR (Member who is not creator OR time expired): hide menu entirely
                                        if (!canDelete) {
                                          return const SizedBox.shrink();
                                        }

                                        // Otherwise (creator within time window), show delete button
                                        return PopupMenuButton<String>(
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
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                });
          },
        ),
      ),
      floatingActionButton: StreamBuilder<String>(
        stream: _authService.getUserRoleStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          // If the role is Viewer, show NOTHING
          if (snapshot.hasData && snapshot.data == 'Viewer') {
            return const SizedBox.shrink();
          }
          // If Member, show the Add Button
          return FloatingActionButton(
            onPressed: _showAddFundDialog,
            child: const Icon(Icons.add),
          );
        },
      ),
    );
  }
}