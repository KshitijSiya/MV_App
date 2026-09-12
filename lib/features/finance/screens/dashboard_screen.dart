import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/core/services/update_service.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/bill_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/export_service.dart';
import 'package:mv_app/core/utils/file_saver.dart' as saver;
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/features/more/screens/profile_screen.dart';
import 'package:mv_app/features/finance/screens/festival_hub_screen.dart';
import 'package:mv_app/core/utils/loading_messages.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  static void resetAutoOpen() {
    _DashboardScreenState._hasAutoOpenedPinnedFestival = false;
  }

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final FinanceService _financeService = FinanceService();
  final AuthService _authService = AuthService();
  
  bool _showWebBanner = true;
  late int _selectedYear;
  final List<int> _availableYears = [];
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  @override
  void initState() {
    super.initState();
    _selectedYear = DateTime.now().year;
    // Dynamic Years: 2025 up to (Current Year + 1)
    final int currentYear = DateTime.now().year;
    final int maxYear = currentYear + 1;
    for (int y = 2025; y <= maxYear; y++) {
      _availableYears.add(y);
    }
    if (!_availableYears.contains(_selectedYear)) {
      _selectedYear = _availableYears.last;
    }
  }

  static bool _hasAutoOpenedPinnedFestival = false;

  static const Map<String, IconData> _festivalIconsMap = {
    'ganpati': Icons.temple_hindu,
    'ganpati_celebration': Icons.diversity_3,
    'diwali': Icons.lightbulb,
    'diwali_lantern': Icons.flare,
    'holi': Icons.color_lens,
    'water_splash': Icons.water_drop,
    'kojagiri': Icons.nights_stay,
    'milk_pot': Icons.soup_kitchen,
    'dahihandi': Icons.emoji_events,
    'pyramid': Icons.groups_3,
    'navratri': Icons.music_note,
    'flag': Icons.flag,
    'food': Icons.restaurant,
    'sports': Icons.sports_cricket,
    'star': Icons.stars,
    'celebration': Icons.celebration,
  };

  void _showAddFestivalDialog() {
    final TextEditingController nameController = TextEditingController();
    String selectedIcon = 'event';
    bool isLoading = false;
    final currentUser = _authService.getCurrentUser();
    
    if (currentUser == null) return;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Create New Festival'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Festival Name',
                        hintText: 'e.g. Ganpati Festival',
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
                      autofocus: true,
                    ),
                    const SizedBox(height: 16),
                    Text('Year: $_selectedYear', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    const Text('Choose Festival Icon:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _festivalIconsMap.entries.map((entry) {
                        final isSelected = selectedIcon == entry.key;
                        return InkWell(
                          onTap: () {
                            setDialogState(() {
                              selectedIcon = entry.key;
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.grey.withOpacity(0.3),
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Icon(
                              entry.value,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.onPrimaryContainer
                                  : null,
                              size: 24,
                            ),
                          ),
                        );
                      }).toList(),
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
                          if (nameController.text.isNotEmpty) {
                            setDialogState(() {
                              isLoading = true;
                            });

                            await _financeService.addFestival(
                              name: nameController.text.trim(),
                              year: _selectedYear,
                              type: 'simple',
                              startDate: DateTime.now(),
                              endDate: DateTime.now().add(const Duration(days: 7)),
                              createdBy: currentUser.uid,
                              iconName: selectedIcon,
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
                      : const Text('Create'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showEditFestivalDialog(FestivalModel festival) {
    final TextEditingController nameController = TextEditingController(text: festival.name);
    String selectedIcon = festival.iconName;
    bool isLoading = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Festival'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Festival Name',
                      ),
                      inputFormatters: [LengthLimitingTextInputFormatter(30)],
                    ),
                    const SizedBox(height: 16),
                    const Text('Choose Festival Icon:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _festivalIconsMap.entries.map((entry) {
                        final isSelected = selectedIcon == entry.key;
                        return InkWell(
                          onTap: () {
                            setDialogState(() {
                              selectedIcon = entry.key;
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.grey.withOpacity(0.3),
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Icon(
                              entry.value,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.onPrimaryContainer
                                  : null,
                              size: 24,
                            ),
                          ),
                        );
                      }).toList(),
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
                          if (nameController.text.isNotEmpty) {
                            setDialogState(() {
                              isLoading = true;
                            });

                            await _financeService.updateFestival(
                              festivalId: festival.id,
                              newName: nameController.text.trim(),
                              iconName: selectedIcon,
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

  void _showCloneYearDialog(List<FestivalModel> currentFestivals) {
    int sourceYear = _selectedYear - 1;
    if (!_availableYears.contains(sourceYear)) {
      sourceYear = _availableYears.firstWhere((y) => y != _selectedYear, orElse: () => _selectedYear - 1);
    }

    showDialog(
      context: context,
      builder: (ctx) {
        final List<FestivalModel> previousFestivals = [];
        final List<FestivalModel> selectedToClone = [];
        bool isLoadingFestivals = true;
        bool isCloning = false;
        bool isInitialized = false;

        // Load initially
        void loadSourceFestivals(int year, StateSetter setDialogState) async {
          setDialogState(() {
            isLoadingFestivals = true;
            previousFestivals.clear();
            selectedToClone.clear();
          });
          final list = await _financeService.getFestivalsStream(year).first;
          setDialogState(() {
            isLoadingFestivals = false;
            previousFestivals.addAll(list);
            selectedToClone.addAll(list); // Check all by default
          });
        }

        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Trigger load once on build safely using the isInitialized flag
            if (!isInitialized) {
              isInitialized = true;
              Future.microtask(() => loadSourceFestivals(sourceYear, setDialogState));
            }

            return AlertDialog(
              title: const Text('Clone Festivals'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Source Year: '),
                        const SizedBox(width: 8),
                        DropdownButton<int>(
                          value: sourceYear,
                          items: _availableYears.where((y) => y != _selectedYear).map((y) {
                            return DropdownMenuItem<int>(
                              value: y,
                              child: Text(y.toString()),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() {
                                sourceYear = val;
                              });
                              loadSourceFestivals(sourceYear, setDialogState);
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Select festivals to clone:'),
                    const SizedBox(height: 8),
                    Expanded(
                      child: isLoadingFestivals
                          ? const Center(child: CircularProgressIndicator())
                          : previousFestivals.isEmpty
                              ? const Center(child: Text('No festivals found in this year.'))
                              : ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: previousFestivals.length,
                                  itemBuilder: (context, index) {
                                    final fest = previousFestivals[index];
                                    final isSelected = selectedToClone.contains(fest);
                                    return CheckboxListTile(
                                      title: Text(fest.name),
                                      value: isSelected,
                                      onChanged: (val) {
                                        setDialogState(() {
                                          if (val == true) {
                                            selectedToClone.add(fest);
                                          } else {
                                            selectedToClone.remove(fest);
                                          }
                                        });
                                      },
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isCloning ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: (isCloning || isLoadingFestivals || selectedToClone.isEmpty)
                      ? null
                      : () async {
                          setDialogState(() {
                            isCloning = true;
                          });
                          
                          final currentUser = _authService.getCurrentUser();
                          if (currentUser != null) {
                            for (var oldFest in selectedToClone) {
                              // Skip if festival with the exact same name already exists in current year
                              if (currentFestivals.any((f) => f.name.toLowerCase() == oldFest.name.toLowerCase())) {
                                continue;
                              }

                              await _financeService.addFestival(
                                name: oldFest.name,
                                year: _selectedYear,
                                type: oldFest.type,
                                // Default dates starting today for 7 days
                                startDate: DateTime.now(),
                                endDate: DateTime.now().add(const Duration(days: 7)),
                                createdBy: currentUser.uid,
                              );
                            }
                          }
                          
                          if (ctx.mounted) {
                            Navigator.of(ctx).pop();
                          }
                        },
                  child: isCloning
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Clone Selected'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showExportDialog() async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    
    // Fetch active festivals list first
    final festivals = await _financeService.getFestivalsStream(_selectedYear).first;
    if (!mounted) return;
    
    String selectedFormat = 'pdf'; // 'pdf' or 'excel'
    String selectedScope = 'yearly'; // 'yearly' or 'festival'
    String? selectedFestivalId;
    String selectedDetail = 'summary'; // 'summary' or 'detailed'
    bool isExporting = false;
    
    if (festivals.isNotEmpty) {
      selectedFestivalId = festivals.first.id;
    }
    
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Export Financial Report'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Format Selection
                    const Text('Format', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment<String>(
                            value: 'pdf',
                            label: Text('PDF'),
                            icon: Icon(Icons.picture_as_pdf, size: 16),
                          ),
                          ButtonSegment<String>(
                            value: 'excel',
                            label: Text('Excel'),
                            icon: Icon(Icons.table_chart, size: 16),
                          ),
                        ],
                        selected: {selectedFormat},
                        onSelectionChanged: (val) {
                          setDialogState(() {
                            selectedFormat = val.first;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Scope Selection
                    const Text('Scope', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment<String>(
                            value: 'yearly',
                            label: Text('Yearly'),
                            icon: Icon(Icons.calendar_today, size: 16),
                          ),
                          ButtonSegment<String>(
                            value: 'festival',
                            label: Text('Festival'),
                            icon: Icon(Icons.celebration, size: 16),
                          ),
                        ],
                        selected: {selectedScope},
                        onSelectionChanged: (val) {
                          setDialogState(() {
                            selectedScope = val.first;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Festival Dropdown (conditional)
                    if (selectedScope == 'festival') ...[
                      const Text('Select Festival', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: selectedFestivalId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: festivals.map((f) {
                          return DropdownMenuItem<String>(
                            value: f.id,
                            child: Text(f.name),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setDialogState(() {
                            selectedFestivalId = val;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Detail level selection (conditional on PDF)
                    if (selectedFormat == 'pdf') ...[
                      const Text('Detail Level', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment<String>(
                              value: 'summary',
                              label: Text('Summary'),
                              icon: Icon(Icons.summarize, size: 16),
                            ),
                            ButtonSegment<String>(
                              value: 'detailed',
                              label: Text('Detailed'),
                              icon: Icon(Icons.receipt_long, size: 16),
                            ),
                          ],
                          selected: {selectedDetail},
                          onSelectionChanged: (val) {
                            setDialogState(() {
                              selectedDetail = val.first;
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isExporting ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: (isExporting || (selectedScope == 'festival' && selectedFestivalId == null))
                      ? null
                      : () async {
                          setDialogState(() {
                            isExporting = true;
                          });

                          saver.SaveFileResult? exportResult;

                          try {
                            if (selectedScope == 'yearly') {
                              final List<FestivalBillModel> allBills = [];
                              final List<FestivalFundModel> allFunds = [];
                              
                              final yearlyFunds = await _financeService.getAllFestivalFundsStream(_selectedYear).first;
                              allFunds.addAll(yearlyFunds);
                              
                              for (final f in festivals) {
                                final fBills = await _financeService.getFestivalBillsStream(f.id).first;
                                allBills.addAll(fBills);
                              }

                              if (selectedFormat == 'pdf') {
                                exportResult = await ExportService.exportToPdf(
                                  festivals: festivals,
                                  isYearly: true,
                                  year: _selectedYear,
                                  bills: allBills,
                                  funds: allFunds,
                                  detailed: selectedDetail == 'detailed',
                                );
                              } else {
                                exportResult = await ExportService.exportToCsv(
                                  festivals: festivals,
                                  isYearly: true,
                                  year: _selectedYear,
                                  bills: allBills,
                                  funds: allFunds,
                                );
                              }
                            } else {
                              if (selectedFestivalId == null) return;
                              
                              final targetFest = festivals.firstWhere((f) => f.id == selectedFestivalId);
                              final fBills = await _financeService.getFestivalBillsStream(targetFest.id).first;
                              final fFunds = await _financeService.getFestivalFundsStream(targetFest.id).first;

                              if (selectedFormat == 'pdf') {
                                exportResult = await ExportService.exportToPdf(
                                  festivals: [targetFest],
                                  isYearly: false,
                                  year: _selectedYear,
                                  bills: fBills,
                                  funds: fFunds,
                                  detailed: selectedDetail == 'detailed',
                                );
                              } else {
                                exportResult = await ExportService.exportToCsv(
                                  festivals: [targetFest],
                                  isYearly: false,
                                  year: _selectedYear,
                                  bills: fBills,
                                  funds: fFunds,
                                );
                              }
                            }

                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }

                            if (exportResult != null) {
                              _showExportActionSheet(context, exportResult);
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                            scaffoldContext.showSnackBar(
                              SnackBar(content: Text('Failed to export: $e')),
                            );
                          }
                        },
                  child: isExporting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Export'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildGlobalBudgetCard() {
    return StreamBuilder<List<FestivalFundModel>>(
      stream: _financeService.getAllFestivalFundsStream(_selectedYear),
      builder: (context, fundsSnapshot) {
        return StreamBuilder<List<BillModel>>(
          stream: _financeService.getAllBillsStream(_selectedYear),
          builder: (context, billsSnapshot) {
            
            if (fundsSnapshot.connectionState == ConnectionState.waiting ||
                billsSnapshot.connectionState == ConnectionState.waiting) {
               return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
            }

            final funds = fundsSnapshot.data ?? [];
            final bills = billsSnapshot.data ?? [];

            final double totalFunds = funds.fold(0.0, (sum, f) => sum + f.amount);
            
            final double cashSpent = bills
                .where((b) => !b.isReimbursement)
                .fold(0.0, (sum, b) => sum + b.totalAmount);
                
            final double pendingDues = bills
                .where((b) => b.isReimbursement)
                .fold(0.0, (sum, b) => sum + b.totalAmount);
                
            final double currentBalance = totalFunds - cashSpent;

            return Card(
              margin: const EdgeInsets.all(16),
              elevation: 2,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primaryContainer.withOpacity(0.4),
                      Theme.of(context).colorScheme.surface,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                ),
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Text('Yearly Budget $_selectedYear', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildSummaryColumn(_currencyFormat.format(totalFunds), 'Total Funds'),
                        _buildSummaryColumn(_currencyFormat.format(currentBalance), 'Cash Balance', isBalance: true),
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
          },
        );
      },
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            const Text('Dashboard '),
            const SizedBox(width: 8),
            // Global Year Selector
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedYear,
                  isDense: true,
                  icon: const Icon(Icons.arrow_drop_down, size: 20),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  items: _availableYears.map((year) {
                    return DropdownMenuItem<int>(
                      value: year,
                      child: Text(year.toString()),
                    );
                  }).toList(),
                  onChanged: (newYear) {
                    if (newYear != null) {
                      setState(() {
                        _selectedYear = newYear;
                      });
                    }
                  },
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Export Financial Report',
            icon: const Icon(Icons.ios_share),
            onPressed: _showExportDialog,
          ),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 0. Web Download Banner (Dismissible)
          _buildWebDownloadBanner(),

          // 1. Global Budget Card
          _buildGlobalBudgetCard(),
          
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0),
            child: Divider(),
          ),
          
          // 2. Festivals List or Empty/Clone State
          Expanded(
            child: StreamBuilder<List<FestivalModel>>(
              stream: _financeService.getFestivalsStream(_selectedYear),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error loading festivals: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingIndicator();
                }

                final festivals = snapshot.data ?? [];

                // Auto-open pinned festival once per session on initial load
                if (!_hasAutoOpenedPinnedFestival && festivals.isNotEmpty) {
                  final pinned = festivals.where((f) => f.isPinned).firstOrNull;
                  if (pinned != null) {
                    _hasAutoOpenedPinnedFestival = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => FestivalHubScreen(festivalId: pinned.id),
                        ),
                      );
                    });
                  }
                }

                // Sort pinned festivals to the top, then recent festivals first (newest to oldest)
                festivals.sort((a, b) {
                  if (a.isPinned && !b.isPinned) return -1;
                  if (!a.isPinned && b.isPinned) return 1;
                  return b.startDate.compareTo(a.startDate);
                });

                // EMPTY STATE
                if (festivals.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.event_busy, size: 64, color: Colors.grey.shade400),
                        const SizedBox(height: 16),
                        Text(
                          'No festivals found for $_selectedYear',
                          style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  );
                }

                // FESTIVALS LIST
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: festivals.length,
                  itemBuilder: (context, index) {
                    final festival = festivals[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      shape: festival.isPinned
                          ? RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
                            )
                          : null,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => FestivalHubScreen(
                                festivalId: festival.id,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: festival.isPinned
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).colorScheme.primaryContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  FestivalModel.getIconData(festival.iconName),
                                  color: festival.isPinned
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            festival.name,
                                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (festival.isPinned) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context).colorScheme.primary.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.push_pin, size: 12, color: Theme.of(context).colorScheme.primary),
                                                const SizedBox(width: 2),
                                                Text(
                                                  'ACTIVE',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: Theme.of(context).colorScheme.primary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              StreamBuilder<String>(
                                stream: _authService.getUserRoleStream(),
                                builder: (context, roleSnap) {
                                  if (roleSnap.data == 'Admin') {
                                    return PopupMenuButton<String>(
                                      onSelected: (val) {
                                        if (val == 'edit') {
                                          _showEditFestivalDialog(festival);
                                        } else if (val == 'pin') {
                                          _financeService.togglePinFestival(
                                            festivalId: festival.id,
                                            isPinned: !festival.isPinned,
                                          );
                                        } else if (val == 'delete') {
                                          _showDeleteFestivalConfirmation(festival);
                                        }
                                      },
                                      itemBuilder: (ctx) => [
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(Icons.edit, size: 18),
                                              SizedBox(width: 8),
                                              Text('Edit Name & Icon'),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'pin',
                                          child: Row(
                                            children: [
                                              Icon(festival.isPinned ? Icons.push_pin_outlined : Icons.push_pin, size: 18),
                                              SizedBox(width: 8),
                                              Text(festival.isPinned ? 'Unpin Festival' : 'Pin as Active Festival'),
                                            ],
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete, size: 18, color: Colors.red),
                                              SizedBox(width: 8),
                                              Text('Delete Festival', style: TextStyle(color: Colors.red)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  }
                                  return const Icon(Icons.chevron_right);
                                },
                              ),
                            ],
                          ),
                        ),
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
        builder: (context, roleSnapshot) {
          if (roleSnapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          // Only show FABs if user is Admin
          if (roleSnapshot.hasData && roleSnapshot.data == 'Admin') {
            return StreamBuilder<List<FestivalModel>>(
              stream: _financeService.getFestivalsStream(_selectedYear),
              builder: (context, festSnapshot) {
                if (festSnapshot.connectionState == ConnectionState.waiting) {
                  // Do not show any FAB buttons while the dashboard is loading
                  return const SizedBox.shrink();
                }

                final festivals = festSnapshot.data ?? [];
                final showClone = _selectedYear > 2024;

                return Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (showClone) ...[
                      FloatingActionButton.small(
                        heroTag: 'clone_btn',
                        tooltip: 'Clone Festivals',
                        onPressed: () => _showCloneYearDialog(festivals),
                        child: const Icon(Icons.copy),
                      ),
                      const SizedBox(width: 16),
                    ],
                    FloatingActionButton(
                      heroTag: 'add_btn',
                      tooltip: 'New Festival',
                      onPressed: _showAddFestivalDialog,
                      child: const Icon(Icons.add),
                    ),
                  ],
                );
              }
            );
          }
          // Hide for Viewers and Members
          return const SizedBox.shrink();
        },
      ),
    );
  }

  void _showExportActionSheet(BuildContext context, saver.SaveFileResult result) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      result.mimeType == 'application/pdf' ? Icons.picture_as_pdf : Icons.table_chart,
                      color: Theme.of(context).colorScheme.primary,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Report Generated',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            result.fileName,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.grey[600],
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await saver.openExportedFile(result);
                  },
                  icon: const Icon(Icons.visibility),
                  label: const Text('Open Report'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await saver.shareExportedFile(result);
                  },
                  icon: const Icon(Icons.share),
                  label: const Text('Share on WhatsApp / Apps'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWebDownloadBanner() {
    if (!kIsWeb || !_showWebBanner) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.android, color: Colors.green, size: 22),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Get Android App for better experience!',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () async {
              final config = await UpdateService().getUpdateConfig();
              final url = config?.updateUrl ?? '';
              if (url.isNotEmpty) {
                final uri = Uri.parse(url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                  return;
                }
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('APK download link is coming soon!')),
                );
              }
            },
            child: const Text('Download', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              setState(() {
                _showWebBanner = false;
              });
            },
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  void _showDeleteFestivalConfirmation(FestivalModel festival) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Festival?'),
        content: Text('Are you sure you want to delete "${festival.name}" and all associated records?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await _financeService.deleteFestival(festivalId: festival.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Deleted "${festival.name}"')),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
