import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/budget_summary_card.dart';
import 'package:mv_app/features/finance/utils/budget.dart';
import 'package:mv_app/core/services/update_service.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/finance/services/export_service.dart';
import 'package:mv_app/core/utils/file_saver.dart' as saver;
import 'package:mv_app/features/more/screens/profile_screen.dart';
import 'package:mv_app/features/finance/screens/festival_hub_screen.dart';
import 'package:mv_app/core/utils/loading_messages.dart';
import 'package:mv_app/core/utils/shared_stream.dart';
import 'package:mv_app/core/widgets/online_only.dart';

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

  bool _showWebBanner = true;
  late int _selectedYear;
  final List<int> _availableYears = [];

  // One listener each per selected year, shared by every widget that shows
  // them; recreated only when the year changes (CONVENTIONS §12, T08).
  late SharedStream<List<FestivalModel>> _festivalsStream;
  late SharedStream<List<FestivalFundModel>> _yearFundsStream;
  late SharedStream<List<FestivalBillModel>> _yearBillsStream;

  void _openYearStreams() {
    _festivalsStream = SharedStream(_financeService.getFestivalsStream(_selectedYear));
    _yearFundsStream = SharedStream(_financeService.getAllFestivalFundsStream(_selectedYear));
    _yearBillsStream = SharedStream(_financeService.getAllBillsStream(_selectedYear));
  }

  void _closeYearStreams() {
    _festivalsStream.dispose();
    _yearFundsStream.dispose();
    _yearBillsStream.dispose();
  }

  void _selectYear(int year) {
    if (year == _selectedYear) return;
    setState(() {
      _closeYearStreams();
      _selectedYear = year;
      _openYearStreams();
    });
  }

  @override
  void dispose() {
    _closeYearStreams();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _selectedYear = DateTime.now().year;
    // Dynamic Years: first year up to (Current Year + 1) (D20)
    final int currentYear = DateTime.now().year;
    final int maxYear = currentYear + 1;
    for (int y = AppLimits.firstYear; y <= maxYear; y++) {
      _availableYears.add(y);
    }
    if (!_availableYears.contains(_selectedYear)) {
      _selectedYear = _availableYears.last;
    }
    _openYearStreams();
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
    final uid = context.read<CurrentUserProvider>().uid;

    if (uid == null) return;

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
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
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
                                    : Colors.grey.withValues(alpha: 0.3),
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
                          if (nameController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter a festival name.')),
                            );
                            return;
                          }
                          setDialogState(() {
                            isLoading = true;
                          });
                          bool ok = false;
                          try {
                            ok = await runSafeSave(
                              context,
                              () => _financeService.addFestival(
                                name: nameController.text.trim(),
                                year: _selectedYear,
                                type: 'simple',
                                createdBy: uid,
                                iconName: selectedIcon,
                              ),
                            );
                          } finally {
                            if (ctx.mounted) setDialogState(() => isLoading = false);
                          }
                          if (ok && ctx.mounted) {
                            Navigator.of(ctx).pop();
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
                      inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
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
                                    : Colors.grey.withValues(alpha: 0.3),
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
                          if (nameController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter a festival name.')),
                            );
                            return;
                          }
                          setDialogState(() {
                            isLoading = true;
                          });
                          bool ok = false;
                          try {
                            ok = await runSafeSave(
                              context,
                              () => _financeService.updateFestival(
                                festivalId: festival.id,
                                newName: nameController.text.trim(),
                                iconName: selectedIcon,
                              ),
                            );
                          } finally {
                            if (ctx.mounted) setDialogState(() => isLoading = false);
                          }
                          if (ok && ctx.mounted) {
                            Navigator.of(ctx).pop();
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
                          final uid = context.read<CurrentUserProvider>().uid;
                          if (uid == null) return;

                          // Skip any name that already exists this year (or twice in
                          // the selection), case-insensitive.
                          final existing = currentFestivals.map((f) => f.name.toLowerCase()).toSet();
                          final toClone = <FestivalModel>[];
                          for (final oldFest in selectedToClone) {
                            if (existing.add(oldFest.name.toLowerCase())) toClone.add(oldFest);
                          }
                          final skipped = selectedToClone.length - toClone.length;

                          if (toClone.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(skipped == 1
                                  ? 'Nothing cloned: that festival already exists in $_selectedYear.'
                                  : 'Nothing cloned: all $skipped festivals already exist in $_selectedYear.'),
                            ));
                            return;
                          }

                          setDialogState(() {
                            isCloning = true;
                          });

                          final cloned = toClone.length;
                          final summary = StringBuffer(
                              'Cloned $cloned ${cloned == 1 ? 'festival' : 'festivals'}');
                          if (skipped > 0) {
                            summary.write(', skipped $skipped that already ${skipped == 1 ? 'exists' : 'exist'}');
                          }
                          summary.write('.');

                          bool ok = false;
                          try {
                            ok = await runSafeSave(
                              context,
                              () => _financeService.cloneFestivals(
                                sources: toClone,
                                year: _selectedYear,
                                createdBy: uid,
                              ),
                              successMessage: summary.toString(),
                            );
                          } finally {
                            if (ctx.mounted) setDialogState(() => isCloning = false);
                          }

                          if (ok && ctx.mounted) {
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
    final festivals = await _festivalsStream.stream.first;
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
                              
                              final yearlyFunds = await _yearFundsStream.stream.first;
                              final liveIds = {for (final f in festivals) f.id};
                              allFunds.addAll(yearlyFunds.where((f) => liveIds.contains(f.festivalId)));
                              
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

  static final NumberFormat _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  /// Budget of each festival, from the year's already-loaded receipts and
  /// collections (T10: the Admin's "₹X unsettled" chip).
  Map<String, BudgetSummary> _budgetsByFestival(List<FestivalBillModel> bills, List<FestivalFundModel> funds) {
    final billsBy = <String, List<FestivalBillModel>>{};
    final fundsBy = <String, List<FestivalFundModel>>{};
    for (final b in bills) {
      (billsBy[b.festivalId] ??= []).add(b);
    }
    for (final f in funds) {
      (fundsBy[f.festivalId] ??= []).add(f);
    }
    return {
      for (final id in {...billsBy.keys, ...fundsBy.keys})
        id: computeBudget(billsBy[id] ?? const [], fundsBy[id] ?? const []),
    };
  }

  Widget _buildGlobalBudgetCard() {
    return StreamBuilder<List<FestivalModel>>(
      stream: _festivalsStream.stream,
      builder: (context, festivalsSnapshot) {
        return StreamBuilder<List<FestivalFundModel>>(
          stream: _yearFundsStream.stream,
          builder: (context, fundsSnapshot) {
            return StreamBuilder<List<FestivalBillModel>>(
              stream: _yearBillsStream.stream,
              builder: (context, billsSnapshot) {
                if (festivalsSnapshot.connectionState == ConnectionState.waiting ||
                    fundsSnapshot.connectionState == ConnectionState.waiting ||
                    billsSnapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
                }

                // Only items of this year's live festivals count (T09,
                // CONVENTIONS §5): never those of a festival in Trash.
                final liveIds = {for (final f in festivalsSnapshot.data ?? <FestivalModel>[]) f.id};
                return BudgetSummaryCard(
                  summary: computeBudget(
                    (billsSnapshot.data ?? []).where((b) => liveIds.contains(b.festivalId)).toList(),
                    (fundsSnapshot.data ?? []).where((f) => liveIds.contains(f.festivalId)).toList(),
                  ),
                  title: 'Yearly Budget $_selectedYear',
                  tintOpacity: 0.4,
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<CurrentUserProvider>();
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
                    if (newYear != null) _selectYear(newYear);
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
          Builder(
            builder: (context) {
              if (!user.isLoaded) return const SizedBox.shrink();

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
              stream: _festivalsStream.stream,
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

                // Pinned festival on top, then oldest-created → newest (D16).
                festivals.sort((a, b) {
                  if (a.isPinned && !b.isPinned) return -1;
                  if (!a.isPinned && b.isPinned) return 1;
                  return a.createdAt.compareTo(b.createdAt);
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

                // FESTIVALS LIST. The Admin's "₹X unsettled" chip (T10, D28)
                // uses the year's receipts and collections already loaded for
                // the budget card: no extra reads.
                return StreamBuilder<List<FestivalBillModel>>(
                  stream: _yearBillsStream.stream,
                  builder: (context, billsSnapshot) => StreamBuilder<List<FestivalFundModel>>(
                  stream: _yearFundsStream.stream,
                  builder: (context, fundsSnapshot) {
                final budgets = user.isAdmin
                    ? _budgetsByFestival(billsSnapshot.data ?? const [], fundsSnapshot.data ?? const [])
                    : const <String, BudgetSummary>{};
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: festivals.length,
                  itemBuilder: (context, index) {
                    final festival = festivals[index];
                    final isLocked = festival.isEffectivelyLocked();
                    final unsettled = isLocked ? (budgets[festival.id]?.unsettled ?? 0) : 0;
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
                                        // Lock icon for everyone (D28).
                                        if (isLocked) ...[
                                          const SizedBox(width: 6),
                                          Tooltip(
                                            message: 'Locked',
                                            child: Icon(Icons.lock, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                          ),
                                        ],
                                        if (festival.isPinned) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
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
                                    // Admin only: money left to settle (D28).
                                    if (user.isAdmin && unsettled > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          '${_currency.format(unsettled)} unsettled',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context).colorScheme.error,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Builder(
                                builder: (context) {
                                  if (user.isAdmin) {
                                    return OnlineOnly(child: PopupMenuButton<String>(
                                      onSelected: (val) {
                                        if (val == 'edit') {
                                          _showEditFestivalDialog(festival);
                                        } else if (val == 'pin') {
                                          runSafeSave(
                                            context,
                                            () => _financeService.togglePinFestival(
                                              festivalId: festival.id,
                                              isPinned: !festival.isPinned,
                                            ),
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
                                        // A locked festival can't be deleted: unlock it first (T10).
                                        if (!isLocked)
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
                                    ));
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
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: Builder(
        builder: (context) {
          // Hidden until the role has loaded (no flashing + button), CONVENTIONS §7.
          if (!user.isLoaded) {
            return const SizedBox.shrink();
          }
          // Only show FABs if user is Admin
          if (user.isAdmin) {
            return StreamBuilder<List<FestivalModel>>(
              stream: _festivalsStream.stream,
              builder: (context, festSnapshot) {
                if (festSnapshot.connectionState == ConnectionState.waiting) {
                  // Do not show any FAB buttons while the dashboard is loading
                  return const SizedBox.shrink();
                }

                final festivals = festSnapshot.data ?? [];
                final showClone = _selectedYear >= AppLimits.firstYear;

                return OnlineOnly(child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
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
                ));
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
        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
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
        content: Text(
          'Move "${festival.name}" and all of its receipts and collections to Trash? '
          'The Admin can restore it there for ${AppLimits.trashRetentionDays} days.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          AsyncActionButton(
            label: 'Delete',
            filled: true,
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final user = ctx.read<CurrentUserProvider>();
              final ok = await runSafeSave(
                ctx,
                () => _financeService.deleteFestival(
                  festivalId: festival.id,
                  deletedBy: user.uidOrEmpty,
                  deletedByUsername: user.username,
                ),
                successMessage: 'Moved "${festival.name}" to Trash',
                timeout: AppLimits.bulkJobTimeout,
              );
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }
}
