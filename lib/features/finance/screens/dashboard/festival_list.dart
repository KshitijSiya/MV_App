// lib/features/finance/screens/dashboard/festival_list.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/utils/loading_messages.dart';
import 'package:mv_app/core/utils/shared_stream.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/screens/dashboard/festival_card.dart';
import 'package:mv_app/features/finance/screens/festival/festival_hub_screen.dart';
import 'package:mv_app/features/finance/utils/budget.dart';

/// The year's festivals on the dashboard: pinned first, then oldest first
/// (D16), empty state, and the once-per-session auto-open of the pinned
/// festival. Streams belong to the dashboard (created once per year).
class FestivalList extends StatelessWidget {
  const FestivalList({
    super.key,
    required this.festivalsStream,
    required this.yearBillsStream,
    required this.yearFundsStream,
    required this.selectedYear,
  });

  final SharedStream<List<FestivalModel>> festivalsStream;
  final SharedStream<List<FestivalBillModel>> yearBillsStream;
  final SharedStream<List<FestivalFundModel>> yearFundsStream;
  final int selectedYear;

  /// The pinned festival opens by itself once per app session (D19);
  /// `DashboardScreen.resetAutoOpen` clears it on logout.
  static bool hasAutoOpenedPinnedFestival = false;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<CurrentUserProvider>();
    return StreamBuilder<List<FestivalModel>>(
      stream: festivalsStream.stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error loading festivals: ${snapshot.error}'));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingIndicator();
        }

        final festivals = snapshot.data ?? [];

        // Auto-open pinned festival once per session on initial load
        if (!FestivalList.hasAutoOpenedPinnedFestival && festivals.isNotEmpty) {
          final pinned = festivals.where((f) => f.isPinned).firstOrNull;
          if (pinned != null) {
            FestivalList.hasAutoOpenedPinnedFestival = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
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
                  'No festivals found for $selectedYear',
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
          stream: yearBillsStream.stream,
          builder: (context, billsSnapshot) => StreamBuilder<List<FestivalFundModel>>(
          stream: yearFundsStream.stream,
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
            return FestivalCard(festival: festival, isLocked: isLocked, unsettled: unsettled);
          },
        );
          },
          ),
        );
      },
    );
  }
}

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
