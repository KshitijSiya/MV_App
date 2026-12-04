import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/widgets/budget_summary_card.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/utils/budget.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/screens/add_bill_screen.dart';
import 'package:mv_app/features/more/screens/profile_screen.dart';
import 'package:mv_app/features/hub/screens/hub/hub_tab.dart';
import 'package:mv_app/features/finance/screens/festival/add_collection_dialog.dart';
import 'package:mv_app/features/finance/screens/festival/collections_tab.dart';
import 'package:mv_app/features/finance/screens/festival/expenses_tab.dart';
import 'package:mv_app/features/finance/screens/festival/festival_admin_menu.dart';
import 'package:mv_app/features/finance/screens/festival/schedule_tab.dart';

class FestivalHubScreen extends StatefulWidget {
  final String festivalId;

  const FestivalHubScreen({super.key, required this.festivalId});

  @override
  State<FestivalHubScreen> createState() => _FestivalHubScreenState();
}

class _FestivalHubScreenState extends State<FestivalHubScreen> with SingleTickerProviderStateMixin {
  final FinanceService _financeService = FinanceService();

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
                  // Admin festival settings (rename, lock/unlock, log, delete)
                  Builder(
                    builder: (context) {
                      if (user.isAdmin) {
                        return FestivalAdminMenu(festival: festival, budget: budget, isLocked: isReadOnly);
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
                  if (isReadOnly) LockedBanner(festival: festival, isAdmin: user.isAdmin, budget: budget),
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
                                    onPressed: () => showAddCollectionDialog(
                                      context,
                                      festival: festival,
                                      currentCashBalance: budget.cashBalance,
                                    ),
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
                            ? ExpensesTab(bills: bills, isReadOnly: isReadOnly)
                            : CollectionsTab(funds: funds, isReadOnly: isReadOnly, festivalId: _currentFestivalId),
                      ),
                    ],
                  ),

                  // Tab 2: Hub (To-Do, Notes, Vendors, Memories)
                  HubTab(festival: festival, isLocked: isReadOnly),

                  // Tab 3: Advanced Schedule (Conditional)
                  if (festival.type == 'advanced')
                    ScheduleTab(festival: festival),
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

}
