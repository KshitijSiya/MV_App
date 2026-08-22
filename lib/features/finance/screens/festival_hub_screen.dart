import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/features/finance/screens/add_bill_screen.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';
import 'package:mv_app/features/more/screens/profile_screen.dart';

class FestivalHubScreen extends StatefulWidget {
  final String festivalId;

  const FestivalHubScreen({super.key, required this.festivalId});

  @override
  State<FestivalHubScreen> createState() => _FestivalHubScreenState();
}

class _FestivalHubScreenState extends State<FestivalHubScreen> with SingleTickerProviderStateMixin {
  final FinanceService _financeService = FinanceService();
  final AuthService _authService = AuthService();
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  late TabController _tabController;
  late String _currentFestivalId;
  FestivalModel? _currentFestival;
  List<FestivalModel> _allFestivalYears = [];
  bool _isLoadingYears = true;
  int _financeSegmentIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _currentFestivalId = widget.festivalId;
    _loadFestivalAndYears();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _loadFestivalAndYears() async {
    final fest = await _financeService.getFestivalStream(_currentFestivalId).first;
    final int requiredTabLength = fest.type == 'advanced' ? 3 : 2;

    if (_tabController.length != requiredTabLength) {
      _tabController.dispose();
      _tabController = TabController(length: requiredTabLength, vsync: this);
    }

    setState(() {
      _currentFestival = fest;
    });

    _financeService.getSameNamedFestivalsStream(fest.name).listen((list) {
      if (mounted) {
        setState(() {
          _allFestivalYears = list;
          _isLoadingYears = false;
        });
      }
    });
  }

  // --- Add Fund Dialog ---
  void _showAddFundDialog(double currentCashBalance) {
    if (_currentFestival == null) return;
    
    final TextEditingController amountController = TextEditingController();
    final TextEditingController receivedFromController = TextEditingController();
    final TextEditingController handledByController = TextEditingController();
    bool isRefund = false;
    bool isLoading = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isRefund ? 'Refund' : 'Add Fund Contribution'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: amountController,
                      decoration: InputDecoration(
                        labelText: isRefund ? 'Refund Amount (₹)' : 'Amount (₹)',
                        suffixIcon: isRefund && currentCashBalance > 0
                            ? IconButton(
                                icon: const Icon(Icons.bolt, color: Colors.amber),
                                tooltip: 'Autofill remaining balance',
                                onPressed: () {
                                  amountController.text = currentCashBalance.toInt().toString();
                                },
                              )
                            : null,
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(7),
                      ],
                      autofocus: true,
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      title: const Text('Is Refund?'),
                      value: isRefund,
                      onChanged: (val) {
                        setDialogState(() {
                          isRefund = val;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: receivedFromController,
                      decoration: InputDecoration(
                        labelText: isRefund ? 'Refunded To' : 'Received From',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: handledByController,
                      decoration: const InputDecoration(labelText: 'Handled By'),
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
                          final rawAmount = int.tryParse(amountController.text) ?? 0;
                          if (rawAmount > 0 && receivedFromController.text.isNotEmpty) {
                            setDialogState(() {
                              isLoading = true;
                            });

                            final currentUser = _authService.getCurrentUser();
                            if (currentUser != null) {
                              final finalAmount = isRefund ? -rawAmount : rawAmount;
                              final newFund = FestivalFundModel(
                                id: '',
                                festivalId: _currentFestivalId,
                                amount: finalAmount,
                                dateReceived: DateTime.now(),
                                year: _currentFestival!.year,
                                createdBy: currentUser.uid,
                                createdAt: DateTime.now(),
                                updatedAt: DateTime.now(),
                                receivedFrom: receivedFromController.text.trim(),
                                handledBy: handledByController.text.trim(),
                              );

                              await _financeService.addFestivalFund(
                                festivalId: _currentFestivalId,
                                fund: newFund,
                                username: currentUser.email ?? 'Unknown',
                              );
                            }

                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                          }
                        },
                  child: isLoading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // --- Delete Fund Dialog ---
  void _showDeleteFundDialog(FestivalFundModel fund) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Fund Contribution?'),
        content: Text('Are you sure you want to delete the contribution of ${_currencyFormat.format(fund.amount)} from ${fund.receivedFrom}?'),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
            onPressed: () async {
              final currentUser = _authService.getCurrentUser();
              if (currentUser != null) {
                await _financeService.deleteFestivalFund(
                  festivalId: _currentFestivalId,
                  fundId: fund.id,
                  deletedBy: currentUser.uid,
                  deletedByUsername: currentUser.email ?? 'Unknown',
                );
              }
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
            },
          ),
        ],
      ),
    );
  }

  // --- Rename Festival Dialog ---
  void _showRenameFestivalDialog() {
    if (_currentFestival == null) return;
    final controller = TextEditingController(text: _currentFestival!.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Festival'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Festival Name'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          TextButton(
            child: const Text('Save'),
            onPressed: () async {
              if (controller.text.isNotEmpty) {
                await _financeService.updateFestival(
                  festivalId: _currentFestivalId,
                  newName: controller.text.trim(),
                );
                _loadFestivalAndYears();
                if (ctx.mounted) Navigator.of(ctx).pop();
              }
            },
          ),
        ],
      ),
    );
  }

  // --- Delete Festival Dialog (Type Name Safety) ---
  void _showDeleteFestivalDialog() {
    if (_currentFestival == null) return;
    final controller = TextEditingController();
    bool isMatch = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Delete Festival?', style: TextStyle(color: Colors.red)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WARNING: This will delete the festival "${_currentFestival!.name}" and all of its receipts and collections. This cannot be undone.',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Text('Please type "${_currentFestival!.name}" to confirm:'),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Type festival name',
                  ),
                  autofocus: true,
                  onChanged: (val) {
                    setDialogState(() {
                      isMatch = val.trim() == _currentFestival!.name;
                    });
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                child: const Text('Cancel'),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              TextButton(
                onPressed: !isMatch
                    ? null
                    : () async {
                        await _financeService.deleteFestival(
                          festivalId: _currentFestivalId,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) Navigator.of(context).pop(); 
                      },
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Delete Permanently'),
              ),
            ],
          );
        }
      ),
    );
  }

  // --- UI Widget Components ---
  Widget _buildBudgetHealthCard(double totalFunds, double cashSpent, double pendingDues) {
    final double cashBalance = totalFunds - cashSpent;

    return Card(
      margin: const EdgeInsets.all(16),
      elevation: 2,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [
              Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
              Theme.of(context).colorScheme.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryColumn(_currencyFormat.format(totalFunds), 'Total Funds'),
                _buildSummaryColumn(_currencyFormat.format(cashBalance), 'Cash Balance', isBalance: true),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryColumn(_currencyFormat.format(cashSpent), 'Cash Spent'),
                _buildSummaryColumn(_currencyFormat.format(pendingDues), 'To Be Paid', isColorRed: true),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryColumn(String amount, String label, {bool isBalance = false, bool isColorRed = false}) {
    Color amountColor = Theme.of(context).colorScheme.onSurface;
    if (isBalance) {
      final double balanceValue = double.tryParse(amount.replaceAll(RegExp(r'[₹,]'), '')) ?? 0;
      amountColor = balanceValue >= 0 ? Colors.green : Colors.red;
    } else if (isColorRed) {
      amountColor = Colors.red;
    }

    return Column(
      children: [
        Text(amount, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: amountColor)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }

  Widget _buildExpensesTab(List<FestivalBillModel> bills, bool isReadOnly) {
    if (bills.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text('No receipts uploaded yet.', style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: bills.length,
      itemBuilder: (context, index) {
        final bill = bills[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(
              bill.isReimbursement ? Icons.warning : Icons.check_circle,
              color: bill.isReimbursement ? Colors.red : Colors.green,
            ),
            title: Text(bill.title, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${DateFormat.yMMMd().format(bill.receiptDate)} • ${bill.paidBy ?? 'Unknown'}',
            ),
            trailing: Text(
              _currencyFormat.format(bill.totalAmount),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: bill.isReimbursement ? Colors.red : Colors.green,
              ),
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => BillDetailsScreen(
                    festivalBill: bill,
                    isReadOnly: isReadOnly,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildCollectionsTab(List<FestivalFundModel> funds, bool isReadOnly) {
    if (funds.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.volunteer_activism, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text('No funds collected yet.', style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: funds.length,
      itemBuilder: (context, index) {
        final fund = funds[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: fund.amount < 0
                  ? Colors.red.withOpacity(0.1)
                  : Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                fund.amount < 0 ? Icons.undo : Icons.currency_rupee,
                color: fund.amount < 0 ? Colors.red : Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            title: Text(fund.receivedFrom, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${DateFormat.yMMMd().format(fund.dateReceived)} • Handled by: ${fund.handledBy}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currencyFormat.format(fund.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: fund.amount < 0 ? Colors.red : Colors.blue,
                  ),
                ),
                StreamBuilder<String>(
                  stream: _authService.getUserRoleStream(),
                  builder: (context, snapshot) {
                    final role = snapshot.data ?? 'Viewer';
                    final currentUser = _authService.getCurrentUser();
                    final canDelete = !isReadOnly && PermissionService.canDeleteFund(
                      fund: fund,
                      currentUserUid: currentUser?.uid ?? '',
                      currentUserRole: role,
                    );
                    if (canDelete) {
                      return PopupMenuButton<String>(
                        onSelected: (val) {
                          if (val == 'delete') {
                            _showDeleteFundDialog(fund);
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      );
                    }
                    return const SizedBox.shrink();
                  }
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_currentFestival == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final festival = _currentFestival!;
    
    // TEMPORARY: Disabled past-year lock for testing so you can add/edit/delete archives
    const isReadOnly = false; 

    return StreamBuilder<List<FestivalBillModel>>(
      stream: _financeService.getFestivalBillsStream(_currentFestivalId),
      builder: (context, billsSnapshot) {
        return StreamBuilder<List<FestivalFundModel>>(
          stream: _financeService.getFestivalFundsStream(_currentFestivalId),
          builder: (context, fundsSnapshot) {
            final bills = billsSnapshot.data ?? [];
            final funds = fundsSnapshot.data ?? [];

            final double totalFunds = funds.fold(0.0, (sum, f) => sum + f.amount);
            final double cashSpent = bills
                .where((b) => !b.isReimbursement)
                .fold(0.0, (sum, b) => sum + b.totalAmount);
            final double pendingDues = bills
                .where((b) => b.isReimbursement)
                .fold(0.0, (sum, b) => sum + b.totalAmount);

            return Scaffold(
              appBar: AppBar(
                title: Row(
                  children: [
                    Text(festival.name),
                    const SizedBox(width: 8),
                    // Year Selector for SAME named festival
                    if (!_isLoadingYears && _allFestivalYears.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _currentFestivalId,
                            isDense: true,
                            icon: const Icon(Icons.arrow_drop_down, size: 16),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            items: _allFestivalYears.map((f) {
                              return DropdownMenuItem<String>(
                                value: f.id,
                                child: Text(f.year.toString()),
                              );
                            }).toList(),
                            onChanged: (newId) {
                              if (newId != null) {
                                setState(() {
                                  _currentFestivalId = newId;
                                  _loadFestivalAndYears();
                                });
                              }
                            },
                          ),
                        ),
                      )
                    else
                      Text('(${festival.year})', style: const TextStyle(fontSize: 14, color: Colors.grey)),
                  ],
                ),
                actions: [
                  // Admin Hub Settings (Rename & Delete)
                  StreamBuilder<String>(
                    stream: _authService.getUserRoleStream(),
                    builder: (context, snapshot) {
                      final role = snapshot.data ?? 'Viewer';
                      if (role == 'Admin') {
                        return PopupMenuButton<String>(
                          icon: const Icon(Icons.settings),
                          onSelected: (val) {
                            if (val == 'rename') {
                              _showRenameFestivalDialog();
                            } else if (val == 'delete') {
                              _showDeleteFestivalDialog();
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename Festival'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete Festival', style: TextStyle(color: Colors.red)),
                            ),
                          ],
                        );
                      }
                      return const SizedBox.shrink();
                    }
                  ),
                  // Profile Icon
                  StreamBuilder<UserModel?>(
                    stream: _authService.getCurrentUserStream(),
                    builder: (context, snapshot) {
                      final userModel = snapshot.data;
                      if (userModel == null) return const SizedBox.shrink();
                      
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: IconButton(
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
                bottom: TabBar(
                  controller: _tabController,
                  tabs: [
                    const Tab(icon: Icon(Icons.account_balance_wallet), text: 'Finance'),
                    const Tab(icon: Icon(Icons.note_alt_outlined), text: 'Notes'),
                    if (festival.type == 'advanced')
                      const Tab(icon: Icon(Icons.event), text: 'Schedule'),
                  ],
                ),
              ),
              body: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Finance Module
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Health card
                      _buildBudgetHealthCard(totalFunds, cashSpent, pendingDues),

                      // Quick Action buttons
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => AddBillScreen(
                                        festival: festival,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.receipt),
                                label: const Text('Add Receipt'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _showAddFundDialog(totalFunds - cashSpent),
                                icon: const Icon(Icons.volunteer_activism),
                                label: const Text('Add Fund / Refund'),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Segmented Pill Control: Expenses vs Collections
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                        child: SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<int>(
                            segments: [
                              ButtonSegment<int>(
                                value: 0,
                                label: Text('Expenses (${bills.length})'),
                                icon: const Icon(Icons.receipt_long, size: 16),
                              ),
                              ButtonSegment<int>(
                                value: 1,
                                label: Text('Collections (${funds.length})'),
                                icon: const Icon(Icons.volunteer_activism, size: 16),
                              ),
                            ],
                            selected: {_financeSegmentIndex},
                            onSelectionChanged: (val) {
                              setState(() {
                                _financeSegmentIndex = val.first;
                              });
                            },
                          ),
                        ),
                      ),

                      const SizedBox(height: 4),

                      // Active list segment
                      Expanded(
                        child: _financeSegmentIndex == 0
                            ? _buildExpensesTab(bills, isReadOnly)
                            : _buildCollectionsTab(funds, isReadOnly),
                      ),
                    ],
                  ),

                  // Tab 2: Notes & Notice Board
                  _buildNotesTab(festival),

                  // Tab 3: Advanced Schedule (Conditional)
                  if (festival.type == 'advanced')
                    _buildScheduleTab(festival),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNotesTab(FestivalModel festival) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.assignment_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '${festival.name} Notice & Notes',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Keep committee announcements, vendor contacts, and task checklists organized here.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScheduleTab(FestivalModel festival) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.event_note,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '${festival.name} Daily Schedule',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Aarti timings, Prasad duty assignments, and Visarjan procession timeline.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
