import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/budget_summary_card.dart';
import 'package:mv_app/core/widgets/date_picker_field.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/utils/budget.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/permission_service.dart';
import 'package:mv_app/features/finance/screens/add_bill_screen.dart';
import 'package:mv_app/features/finance/screens/bill_details_screen.dart';
import 'package:mv_app/features/finance/screens/entry_log_screen.dart';
import 'package:mv_app/features/more/screens/profile_screen.dart';
import 'package:mv_app/features/hub/screens/hub_tab.dart';

class FestivalHubScreen extends StatefulWidget {
  final String festivalId;

  const FestivalHubScreen({super.key, required this.festivalId});

  @override
  State<FestivalHubScreen> createState() => _FestivalHubScreenState();
}

class _FestivalHubScreenState extends State<FestivalHubScreen> with SingleTickerProviderStateMixin {
  final FinanceService _financeService = FinanceService();
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  late TabController _tabController;
  late String _currentFestivalId;
  FestivalModel? _currentFestival;
  List<FestivalModel> _allFestivalYears = [];
  bool _isLoadingYears = true;

  // The open festival's own doc, live, so a lock made on another device shows
  // here at once (T10). Re-created only when the festival changes.
  StreamSubscription<FestivalModel>? _festivalSub;

  // Same-name festivals in other years: one listener, kept while the name
  // stays the same and cancelled in dispose() (T08).
  StreamSubscription<List<FestivalModel>>? _sameNameSub;
  String? _sameNameKey;

  // Receipts and collections of the open festival: created when the festival
  // changes, never in build() (CONVENTIONS §12, T08).
  late Stream<List<FestivalBillModel>> _billsStream;
  late Stream<List<FestivalFundModel>> _fundsStream;

  void _openFestivalStreams() {
    _billsStream = _financeService.getFestivalBillsStream(_currentFestivalId);
    _fundsStream = _financeService.getFestivalFundsStream(_currentFestivalId);
  }
  int _financeSegmentIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _currentFestivalId = widget.festivalId;
    _openFestivalStreams();
    _watchFestival();
  }

  @override
  void dispose() {
    _festivalSub?.cancel();
    _sameNameSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  void _watchFestival() {
    _festivalSub?.cancel();
    final id = _currentFestivalId;
    _festivalSub = _financeService.getFestivalStream(id).listen(
      (fest) {
        if (mounted && id == _currentFestivalId) _onFestival(fest);
      },
      onError: (Object e) => debugPrint('festival stream: $e'),
    );
  }

  void _onFestival(FestivalModel fest) async {
    final int requiredTabLength = fest.type == 'advanced' ? 3 : 2;

    if (_tabController.length != requiredTabLength) {
      _tabController.dispose();
      _tabController = TabController(length: requiredTabLength, vsync: this);
    }

    setState(() {
      _currentFestival = fest;
    });

    final key = FestivalModel.nameLowerOf(fest.name);
    if (_sameNameSub != null && _sameNameKey == key) return;
    await _sameNameSub?.cancel();
    _sameNameKey = key;
    _sameNameSub = _financeService.getSameNamedFestivalsStream(fest.name).listen((list) {
      if (mounted) {
        setState(() {
          _allFestivalYears = list;
          _isLoadingYears = false;
        });
      }
    });
  }

  // --- Add Fund Dialog ---
  void _showAddFundDialog(int currentCashBalance) {
    if (_currentFestival == null) return;
    
    final TextEditingController amountController = TextEditingController();
    final TextEditingController receivedFromController = TextEditingController();
    final TextEditingController handledByController = TextEditingController();
    bool isRefund = false;
    bool isLoading = false;
    // The date the money actually changed hands (D9): default today, no future.
    DateTime dateReceived = DateTime.now();
    String? amountError;
    String? nameError;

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
                      onChanged: (_) {
                        if (amountError != null) setDialogState(() => amountError = null);
                      },
                      decoration: InputDecoration(
                        labelText: isRefund ? 'Refund Amount (₹)' : 'Amount (₹)',
                        errorText: amountError,
                        suffixIcon: isRefund && currentCashBalance > 0
                            ? IconButton(
                                icon: const Icon(Icons.bolt, color: Colors.amber),
                                tooltip: 'Autofill remaining balance',
                                onPressed: () {
                                  amountController.text = currentCashBalance.toString();
                                  setDialogState(() => amountError = null);
                                },
                              )
                            : null,
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(AppLimits.maxAmountDigits),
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
                      onChanged: (_) {
                        if (nameError != null) setDialogState(() => nameError = null);
                      },
                      decoration: InputDecoration(
                        labelText: isRefund ? 'Refunded To' : 'Received From',
                        errorText: nameError,
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: handledByController,
                      decoration: const InputDecoration(labelText: 'Handled By'),
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                    ),
                    const SizedBox(height: 12),
                    DatePickerField(
                      label: isRefund ? 'Date Refunded' : 'Date Received',
                      initialDate: dateReceived,
                      enabled: !isLoading,
                      onChanged: (picked) => setDialogState(() => dateReceived = picked),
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
                          // Inline messages for empty fields (CONVENTIONS §2).
                          final rawAmount = int.tryParse(amountController.text) ?? 0;
                          final hasName = receivedFromController.text.trim().isNotEmpty;
                          if (rawAmount <= 0 || !hasName) {
                            setDialogState(() {
                              amountError = rawAmount <= 0 ? 'Enter an amount' : null;
                              nameError = hasName
                                  ? null
                                  : (isRefund ? 'Enter who it was refunded to' : 'Enter who it was received from');
                            });
                            return;
                          }

                          final user = context.read<CurrentUserProvider>();
                          final uid = user.uid;
                          if (uid == null) return;

                          setDialogState(() {
                            isLoading = true;
                          });

                          bool ok = false;
                          try {
                            final finalAmount = isRefund ? -rawAmount : rawAmount;
                            final newFund = FestivalFundModel(
                              id: '',
                              festivalId: _currentFestivalId,
                              amount: finalAmount,
                              dateReceived: dateReceived,
                              year: _currentFestival!.year,
                              createdBy: uid,
                              createdAt: DateTime.now(),
                              updatedAt: DateTime.now(),
                              receivedFrom: receivedFromController.text.trim(),
                              handledBy: handledByController.text.trim(),
                            );

                            ok = await runSafeSave(
                              context,
                              () => _financeService.addFestivalFund(
                                festivalId: _currentFestivalId,
                                fund: newFund,
                                username: user.username,
                              ),
                            );
                          } finally {
                            // The spinner always stops (CONVENTIONS §2).
                            if (ctx.mounted) {
                              setDialogState(() {
                                isLoading = false;
                              });
                            }
                          }

                          if (ok && ctx.mounted) {
                            Navigator.of(ctx).pop();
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
          AsyncActionButton(
            label: 'Delete',
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () async {
              final user = ctx.read<CurrentUserProvider>();
              final uid = user.uid;
              if (uid == null) return;
              final ok = await runSafeSave(
                ctx,
                () => _financeService.deleteFestivalFund(
                  festivalId: _currentFestivalId,
                  fundId: fund.id,
                  deletedBy: uid,
                  deletedByUsername: user.username,
                ),
              );
              if (ok && ctx.mounted) {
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
          inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
        ),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AsyncActionButton(
            label: 'Save',
            onPressed: () async {
              if (controller.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Please enter a festival name.')),
                );
                return;
              }
              final ok = await runSafeSave(
                ctx,
                () => _financeService.updateFestival(
                  festivalId: _currentFestivalId,
                  newName: controller.text.trim(),
                ),
              );
              if (!ok) return;
              if (ctx.mounted) Navigator.of(ctx).pop();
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
                  'This moves "${_currentFestival!.name}" and all of its receipts and collections to Trash. The Admin can restore it there for ${AppLimits.trashRetentionDays} days; after that it is deleted for good.',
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
              AsyncActionButton(
                label: 'Delete',
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: !isMatch
                    ? null
                    : () async {
                        final user = ctx.read<CurrentUserProvider>();
                        final ok = await runSafeSave(
                          ctx,
                          () => _financeService.deleteFestival(
                            festivalId: _currentFestivalId,
                            deletedBy: user.uidOrEmpty,
                            deletedByUsername: user.username,
                          ),
                          timeout: AppLimits.bulkJobTimeout,
                        );
                        if (!ok) return;
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) Navigator.of(context).pop();
                      },
              ),
            ],
          );
        }
      ),
    );
  }

  // --- Festival lock (T10, D25-D29) ---

  void _openFestivalLog() {
    final festival = _currentFestival;
    if (festival == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EntryLogScreen.festival(festivalId: festival.id, title: festival.name),
      ),
    );
  }

  /// "Locked" banner above both tabs. The Admin also gets Unlock and, when
  /// money is unsettled, "₹X unsettled" (D28).
  Widget _buildLockedBanner(bool isAdmin, BudgetSummary budget) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.lock, size: 20, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Locked — this festival's records are final.",
                    style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
                  ),
                  if (isAdmin && budget.unsettled > 0)
                    Text(
                      '${_currencyFormat.format(budget.unsettled)} unsettled',
                      style: TextStyle(color: scheme.error, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (isAdmin)
              OnlineOnly(
                child: TextButton(
                  onPressed: _showUnlockFestivalDialog,
                  child: const Text('Unlock'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Manual lock: shows the budget, warns about unsettled money but still
  /// allows it (D28). No PDF step (D29).
  void _showLockFestivalDialog(BudgetSummary budget) {
    final festival = _currentFestival;
    if (festival == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Lock ${festival.name}?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Its receipts, collections, notes, to-dos and memories become final. '
                'Nobody can change them, the Admin included, until it is unlocked. Export still works.',
              ),
              BudgetSummaryCard(summary: budget),
              if (budget.unsettled > 0)
                Row(
                  children: [
                    Icon(Icons.warning_amber, color: Theme.of(ctx).colorScheme.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_currencyFormat.format(budget.unsettled)} still unsettled. Lock anyway?',
                        style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AsyncActionButton(
            label: budget.unsettled > 0 ? 'Lock anyway' : 'Lock',
            onPressed: () async {
              final user = ctx.read<CurrentUserProvider>();
              final ok = await runSafeSave(
                ctx,
                () => _financeService.lockFestival(
                  festivalId: festival.id,
                  lockedBy: user.uidOrEmpty,
                  lockedByUsername: user.username,
                ),
                successMessage: '${festival.name} is locked.',
              );
              if (ok && ctx.mounted) Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  /// Deliberate unlock (D25): type the exact name and a reason. Works for a
  /// manual lock and an auto-lock; restarts the 30-day clock (D26).
  void _showUnlockFestivalDialog() {
    final festival = _currentFestival;
    if (festival == null) return;
    final nameController = TextEditingController();
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final canUnlock = nameController.text.trim() == festival.name &&
              reasonController.text.trim().isNotEmpty;
          return AlertDialog(
            title: Text('Unlock ${festival.name}?'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Unlocking lets people change its records again. The unlock and its reason are saved in the festival log.',
                  ),
                  const SizedBox(height: 16),
                  Text('Type "${festival.name}" to confirm:'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'Type festival name',
                    ),
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Reason',
                    ),
                    maxLength: AppLimits.maxUnlockReasonLength,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                child: const Text('Cancel'),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              AsyncActionButton(
                label: 'Unlock',
                onPressed: !canUnlock
                    ? null
                    : () async {
                        final user = ctx.read<CurrentUserProvider>();
                        final ok = await runSafeSave(
                          ctx,
                          () => _financeService.unlockFestival(
                            festivalId: festival.id,
                            reason: reasonController.text.trim(),
                            unlockedBy: user.uidOrEmpty,
                            unlockedByUsername: user.username,
                          ),
                          successMessage: '${festival.name} is unlocked.',
                        );
                        if (ok && ctx.mounted) Navigator.of(ctx).pop();
                      },
              ),
            ],
          );
        },
      ),
    );
  }

  // --- UI Widget Components ---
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
                  ? Colors.red.withValues(alpha: 0.1)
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
                Builder(
                  builder: (context) {
                    final user = context.watch<CurrentUserProvider>();
                    final canDelete = !isReadOnly && PermissionService.canDeleteFund(
                      fund: fund,
                      currentUserUid: user.uidOrEmpty,
                      currentUserRole: user.role,
                    );
                    // View log for everyone who can see the list; Delete only when allowed.
                    return PopupMenuButton<String>(
                      onSelected: (val) {
                        if (val == 'log') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => EntryLogScreen.collection(
                                festivalId: _currentFestivalId,
                                fundId: fund.id,
                                title: fund.receivedFrom,
                              ),
                            ),
                          );
                        } else if (val == 'delete') {
                          _showDeleteFundDialog(fund);
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'log',
                          child: Text('View log'),
                        ),
                        if (canDelete)
                          PopupMenuItem(
                            value: 'delete',
                            // Needs internet (T05); "View log" works offline.
                            enabled: !isOfflineOf(context),
                            child: const Text('Delete', style: TextStyle(color: Colors.red)),
                          ),
                      ],
                    );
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
    
    // Locked by the Admin or after 30 days without activity (T10, D26-D27):
    // every write control is hidden, for everyone including the Admin.
    final isReadOnly = festival.isEffectivelyLocked();

    return StreamBuilder<List<FestivalBillModel>>(
      stream: _billsStream,
      builder: (context, billsSnapshot) {
        return StreamBuilder<List<FestivalFundModel>>(
          stream: _fundsStream,
          builder: (context, fundsSnapshot) {
            final bills = billsSnapshot.data ?? [];
            final funds = fundsSnapshot.data ?? [];

            final budget = computeBudget(bills, funds);
            final user = context.watch<CurrentUserProvider>();

            return Scaffold(
              appBar: AppBar(
                title: Row(
                  children: [
                    Text(festival.name),
                    const SizedBox(width: 8),
                    // Year Selector for SAME named festival
                    // (Needs the current festival in the list: festivals
                    // without `nameLower` are missing until the backfill.)
                    if (!_isLoadingYears &&
                        _allFestivalYears.length > 1 &&
                        _allFestivalYears.any((f) => f.id == _currentFestivalId))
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
                                  _openFestivalStreams();
                                  _watchFestival();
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
                  Builder(
                    builder: (context) {
                      if (user.isAdmin) {
                        return OnlineOnly(child: PopupMenuButton<String>(
                          icon: const Icon(Icons.settings),
                          onSelected: (val) {
                            if (val == 'rename') {
                              _showRenameFestivalDialog();
                            } else if (val == 'lock') {
                              _showLockFestivalDialog(budget);
                            } else if (val == 'unlock') {
                              _showUnlockFestivalDialog();
                            } else if (val == 'log') {
                              _openFestivalLog();
                            } else if (val == 'delete') {
                              _showDeleteFestivalDialog();
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename Festival'),
                            ),
                            PopupMenuItem(
                              value: isReadOnly ? 'unlock' : 'lock',
                              child: Text(isReadOnly ? 'Unlock Festival' : 'Lock Festival'),
                            ),
                            const PopupMenuItem(
                              value: 'log',
                              child: Text('Festival Log'),
                            ),
                            // A locked festival can't be deleted: unlock it first (T10).
                            if (!isReadOnly)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete Festival', style: TextStyle(color: Colors.red)),
                              ),
                          ],
                        ));
                      }
                      return const SizedBox.shrink();
                    }
                  ),
                  // Profile Icon
                  Builder(
                    builder: (context) {
                      if (!user.isLoaded) return const SizedBox.shrink();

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
                              user.username.isNotEmpty ? user.username[0].toUpperCase() : 'U',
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
                    const Tab(icon: Icon(Icons.dashboard_outlined), text: 'Hub'),
                    if (festival.type == 'advanced')
                      const Tab(icon: Icon(Icons.event), text: 'Schedule'),
                  ],
                ),
              ),
              body: Column(
                children: [
                  if (isReadOnly) _buildLockedBanner(user.isAdmin, budget),
                  Expanded(
                    child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Finance Module
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Health card
                      BudgetSummaryCard(summary: budget),

                      // Quick Action buttons (hidden for Viewers and until the role loads)
                      Builder(
                        builder: (context) {
                          if (!user.canWrite || isReadOnly) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                            child: OnlineOnly(child: Row(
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
                                    onPressed: () => _showAddFundDialog(budget.cashBalance),
                                    icon: const Icon(Icons.volunteer_activism),
                                    label: const Text('Add Fund / Refund'),
                                  ),
                                ),
                              ],
                            )),
                          );
                        },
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

                  // Tab 2: Hub (To-Do, Notes, Vendors, Memories)
                  HubTab(festival: festival, isLocked: isReadOnly),

                  // Tab 3: Advanced Schedule (Conditional)
                  if (festival.type == 'advanced')
                    _buildScheduleTab(festival),
                ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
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
