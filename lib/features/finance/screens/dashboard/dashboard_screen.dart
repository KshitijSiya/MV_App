import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/widgets/budget_summary_card.dart';
import 'package:mv_app/features/finance/utils/budget.dart';
import 'package:mv_app/core/services/update_service.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';
import 'package:mv_app/features/more/screens/profile_screen.dart';
import 'package:mv_app/core/utils/shared_stream.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/screens/dashboard/clone_festivals_dialog.dart';
import 'package:mv_app/features/finance/screens/dashboard/export_dialog.dart';
import 'package:mv_app/features/finance/screens/dashboard/festival_dialogs.dart';
import 'package:mv_app/features/finance/screens/dashboard/festival_list.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  static void resetAutoOpen() {
    FestivalList.hasAutoOpenedPinnedFestival = false;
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
            onPressed: () => showExportDialog(
              context,
              festivalsStream: _festivalsStream,
              yearFundsStream: _yearFundsStream,
              selectedYear: _selectedYear,
            ),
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
            child: FestivalList(
              festivalsStream: _festivalsStream,
              yearBillsStream: _yearBillsStream,
              yearFundsStream: _yearFundsStream,
              selectedYear: _selectedYear,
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
                        onPressed: () => showCloneFestivalsDialog(
                          context,
                          currentFestivals: festivals,
                          selectedYear: _selectedYear,
                          availableYears: _availableYears,
                        ),
                        child: const Icon(Icons.copy),
                      ),
                      const SizedBox(width: 16),
                    ],
                    FloatingActionButton(
                      heroTag: 'add_btn',
                      tooltip: 'New Festival',
                      onPressed: () => showAddFestivalDialog(context, selectedYear: _selectedYear),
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

}
