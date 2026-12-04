// lib/features/admin/screens/trash_tab.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/utils/empty_states.dart';
import 'package:mv_app/core/utils/shared_stream.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/core/widgets/online_only.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

/// Admin Management → Trash (T09, D21-D24): deleted festivals, receipts and
/// collections, each with Restore and Delete forever. Items deleted along
/// with their festival are counted on the festival, not listed on their own.
class TrashTab extends StatefulWidget {
  const TrashTab({super.key});

  @override
  State<TrashTab> createState() => _TrashTabState();
}

class _TrashTabState extends State<TrashTab> {
  final FinanceService _financeService = FinanceService();
  final NumberFormat _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  final DateFormat _dateFormat = DateFormat('d MMM yyyy');

  // Three server-filtered queries, created once (CONVENTIONS §12). Shared,
  // because every sub-tab needs all three (counts, restore rules).
  late final SharedStream<List<FestivalModel>> _festivals = SharedStream(_financeService.getDeletedFestivalsStream());
  late final SharedStream<List<FestivalBillModel>> _bills = SharedStream(_financeService.getDeletedBillsStream());
  late final SharedStream<List<FestivalFundModel>> _funds = SharedStream(_financeService.getDeletedFundsStream());

  /// Names of festivals NOT in Trash, read once each (null = festival missing).
  final Map<String, Future<String?>> _liveFestivalNames = {};

  @override
  void dispose() {
    _festivals.dispose();
    _bills.dispose();
    _funds.dispose();
    super.dispose();
  }

  Future<String?> _liveFestivalName(String festivalId) => _liveFestivalNames.putIfAbsent(festivalId, () async {
        try {
          final doc = await FirebaseFirestore.instance.collection('festivals').doc(festivalId).get();
          return doc.exists ? (doc.data()?['name'] as String? ?? 'Festival') : null;
        } catch (_) {
          return 'Festival';
        }
      });

  String _deletesIn(DateTime? deletedAt) {
    // Old items without deletedAt get it on the Admin's next daily run,
    // which starts their full 30 days.
    final purgeAt = (deletedAt ?? DateTime.now()).add(const Duration(days: AppLimits.trashRetentionDays));
    final days = (purgeAt.difference(DateTime.now()).inHours / 24).ceil();
    if (days <= 0) return 'Deletes today';
    return days == 1 ? 'Deletes in 1 day' : 'Deletes in $days days';
  }

  String _deletedLine(String? by, DateTime? at) =>
      'Deleted by ${by ?? 'unknown'}${at != null ? ' on ${_dateFormat.format(at)}' : ''}';

  /// 'individual' or 'festival'. Old items without a reason count as
  /// deleted with their festival if that festival is in Trash.
  String _reason(String? stored, String festivalId, Map<String, FestivalModel> deletedFestivals) =>
      stored ?? (deletedFestivals.containsKey(festivalId) ? DeleteReason.festival : DeleteReason.individual);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FestivalModel>>(
      stream: _festivals.stream,
      builder: (context, festSnap) => StreamBuilder<List<FestivalBillModel>>(
        stream: _bills.stream,
        builder: (context, billSnap) => StreamBuilder<List<FestivalFundModel>>(
          stream: _funds.stream,
          builder: (context, fundSnap) {
            final error = festSnap.error ?? billSnap.error ?? fundSnap.error;
            if (error != null) {
              return Center(child: Text('Could not load Trash: $error', textAlign: TextAlign.center));
            }
            if (!festSnap.hasData || !billSnap.hasData || !fundSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return _buildTabs(festSnap.data!, billSnap.data!, fundSnap.data!);
          },
        ),
      ),
    );
  }

  Widget _buildTabs(List<FestivalModel> festivals, List<FestivalBillModel> bills, List<FestivalFundModel> funds) {
    final deletedFestivals = {for (final f in festivals) f.id: f};
    final individualBills =
        bills.where((b) => _reason(b.deleteReason, b.festivalId, deletedFestivals) == DeleteReason.individual).toList();
    final individualFunds =
        funds.where((f) => _reason(f.deleteReason, f.festivalId, deletedFestivals) == DeleteReason.individual).toList();

    if (festivals.isEmpty && individualBills.isEmpty && individualFunds.isEmpty) {
      return const EmptyState(
        icon: Icons.delete_outline,
        message: 'Trash is empty',
        subtitle: 'Deleted festivals, receipts and collections appear here for ${AppLimits.trashRetentionDays} days.',
      );
    }

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: 'Festivals (${festivals.length})'),
              Tab(text: 'Receipts (${individualBills.length})'),
              Tab(text: 'Collections (${individualFunds.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _list(
                  festivals.length,
                  'No deleted festivals',
                  (i) => _festivalCard(festivals[i], bills, funds, deletedFestivals),
                ),
                _list(
                  individualBills.length,
                  'No deleted receipts',
                  (i) => _billCard(individualBills[i], deletedFestivals),
                ),
                _list(
                  individualFunds.length,
                  'No deleted collections',
                  (i) => _fundCard(individualFunds[i], deletedFestivals),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(int count, String emptyMessage, Widget Function(int i) itemBuilder) {
    if (count == 0) {
      return EmptyState(
        icon: Icons.delete_outline,
        message: emptyMessage,
        subtitle: 'Deleted festivals, receipts and collections appear here for ${AppLimits.trashRetentionDays} days.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: count,
      itemBuilder: (context, i) => itemBuilder(i),
    );
  }

  // ---------- Rows ----------

  Widget _festivalCard(
    FestivalModel festival,
    List<FestivalBillModel> bills,
    List<FestivalFundModel> funds,
    Map<String, FestivalModel> deletedFestivals,
  ) {
    bool withIt(String? reason) => _reason(reason, festival.id, deletedFestivals) == DeleteReason.festival;
    final billCount = bills.where((b) => b.festivalId == festival.id && withIt(b.deleteReason)).length;
    final fundCount = funds.where((f) => f.festivalId == festival.id && withIt(f.deleteReason)).length;

    return _TrashCard(
      icon: FestivalModel.getIconData(festival.iconName),
      title: '${festival.name} (${festival.year})',
      lines: [
        '${_plural(billCount, 'receipt')} · ${_plural(fundCount, 'collection')}',
        _deletedLine(festival.deletedBy, festival.deletedAt),
      ],
      deletesIn: _deletesIn(festival.deletedAt),
      onRestore: () => _restoreFestival(festival),
      onDeleteForever: () => _purgeFestival(festival, bills, funds),
    );
  }

  Widget _billCard(FestivalBillModel bill, Map<String, FestivalModel> deletedFestivals) => _itemCard(
        icon: Icons.receipt_long,
        title: bill.title,
        amount: bill.totalAmount,
        festivalId: bill.festivalId,
        year: bill.year,
        deletedBy: bill.deletedBy,
        deletedAt: bill.deletedAt,
        deletedFestivals: deletedFestivals,
        onRestore: () => _restoreItem(
          bill.title,
          (uid, username) => _financeService.restoreFestivalBill(
            festivalId: bill.festivalId,
            billId: bill.id,
            restoredBy: uid,
            restoredByUsername: username,
          ),
        ),
        onDeleteForever: () => _purgeItem(
          '"${bill.title}"',
          () => _financeService.purgeBill(festivalId: bill.festivalId, billId: bill.id),
        ),
      );

  Widget _fundCard(FestivalFundModel fund, Map<String, FestivalModel> deletedFestivals) {
    final title = fund.amount < 0 ? 'Refund to ${fund.receivedFrom}' : 'From ${fund.receivedFrom}';
    return _itemCard(
      icon: fund.amount < 0 ? Icons.undo : Icons.savings_outlined,
      title: title,
      amount: fund.amount,
      festivalId: fund.festivalId,
      year: fund.year,
      deletedBy: fund.deletedBy,
      deletedAt: fund.deletedAt,
      deletedFestivals: deletedFestivals,
      onRestore: () => _restoreItem(
        title,
        (uid, username) => _financeService.restoreFestivalFund(
          festivalId: fund.festivalId,
          fundId: fund.id,
          restoredBy: uid,
          restoredByUsername: username,
        ),
      ),
      onDeleteForever: () => _purgeItem(
        'this collection (${_currency.format(fund.amount)})',
        () => _financeService.purgeFund(festivalId: fund.festivalId, fundId: fund.id),
      ),
    );
  }

  Widget _itemCard({
    required IconData icon,
    required String title,
    required int amount,
    required String festivalId,
    required int year,
    required String? deletedBy,
    required DateTime? deletedAt,
    required Map<String, FestivalModel> deletedFestivals,
    required Future<void> Function() onRestore,
    required Future<void> Function() onDeleteForever,
  }) {
    final deletedFestival = deletedFestivals[festivalId];
    Widget card(String festivalName, String? restoreBlockedText) => _TrashCard(
          icon: icon,
          title: title,
          amount: _currency.format(amount),
          lines: [
            '$festivalName ($year)',
            _deletedLine(deletedBy, deletedAt),
          ],
          deletesIn: _deletesIn(deletedAt),
          restoreBlockedText: restoreBlockedText,
          onRestore: onRestore,
          onDeleteForever: onDeleteForever,
        );

    // Its festival is in Trash too: restoring this alone is not allowed (D22).
    if (deletedFestival != null) {
      return card(deletedFestival.name, 'Restore ${deletedFestival.name} first');
    }
    return FutureBuilder<String?>(
      future: _liveFestivalName(festivalId),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return card('…', null);
        final name = snap.data;
        return name == null ? card('Festival removed', 'Its festival no longer exists') : card(name, null);
      },
    );
  }

  String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

  // ---------- Actions ----------

  Future<void> _restoreFestival(FestivalModel festival) async {
    final me = context.read<CurrentUserProvider>();
    await runSafeSave(
      context,
      () => _financeService.restoreFestival(
        festivalId: festival.id,
        restoredBy: me.uidOrEmpty,
        restoredByUsername: me.username,
      ),
      timeout: AppLimits.bulkJobTimeout,
      successMessage: 'Restored "${festival.name}"',
    );
  }

  Future<void> _restoreItem(String title, Future<void> Function(String uid, String username) restore) async {
    final me = context.read<CurrentUserProvider>();
    await runSafeSave(
      context,
      () => restore(me.uidOrEmpty, me.username),
      successMessage: 'Restored "$title"',
    );
  }

  Future<bool> _confirmForever(String title, String message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  Future<void> _purgeItem(String what, Future<void> Function() purge) async {
    if (!await _confirmForever('Delete forever?', 'Permanently delete $what and its history? This cannot be undone.')) {
      return;
    }
    if (!mounted) return;
    await runSafeSave(context, purge, successMessage: 'Deleted forever');
  }

  Future<void> _purgeFestival(
    FestivalModel festival,
    List<FestivalBillModel> bills,
    List<FestivalFundModel> funds,
  ) async {
    final billCount = bills.where((b) => b.festivalId == festival.id).length;
    final fundCount = funds.where((f) => f.festivalId == festival.id).length;
    final ok = await _confirmForever(
      'Delete ${festival.name} forever?',
      'This permanently deletes "${festival.name} (${festival.year})" and everything in it: '
          '${_plural(billCount, 'receipt')}, ${_plural(fundCount, 'collection')}, their history, '
          'and its notes, to-dos and memories. This cannot be undone.',
    );
    if (!ok || !mounted) return;

    // Progress dialog while the chunks are deleted.
    final progress = ValueNotifier<double?>(null);
    final navigator = Navigator.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Deleting ${festival.name}…'),
          content: ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (context, value, _) => LinearProgressIndicator(value: value),
          ),
        ),
      ),
    );
    try {
      await runSafeSave(
        context,
        () => _financeService.purgeFestival(
          festival.id,
          onProgress: (done, total) => progress.value = total == 0 ? null : done / total,
        ),
        timeout: AppLimits.bulkJobTimeout,
        successMessage: 'Deleted "${festival.name}" forever',
      );
    } finally {
      navigator.pop();
      progress.dispose();
    }
  }
}

/// One Trash row: what it is, who deleted it and when, days left, and the
/// two actions. Restore is disabled with [restoreBlockedText] when needed.
class _TrashCard extends StatelessWidget {
  const _TrashCard({
    required this.icon,
    required this.title,
    required this.lines,
    required this.deletesIn,
    required this.onRestore,
    required this.onDeleteForever,
    this.amount,
    this.restoreBlockedText,
  });

  final IconData icon;
  final String title;
  final String? amount;
  final List<String> lines;
  final String deletesIn;
  final String? restoreBlockedText;
  final Future<void> Function() onRestore;
  final Future<void> Function() onDeleteForever;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                if (amount != null)
                  Text(amount!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 6),
            for (final line in lines) Text(line, style: muted),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.schedule, size: 14, color: theme.colorScheme.error),
                const SizedBox(width: 4),
                Text(deletesIn, style: TextStyle(fontSize: 12, color: theme.colorScheme.error)),
              ],
            ),
            const Divider(height: 16),
            OnlineOnly(
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (restoreBlockedText != null) Text(restoreBlockedText!, style: muted),
                  AsyncActionButton(
                    label: 'Restore',
                    onPressed: restoreBlockedText == null ? onRestore : null,
                    style: TextButton.styleFrom(foregroundColor: Colors.green),
                  ),
                  AsyncActionButton(
                    label: 'Delete forever',
                    filled: true,
                    onPressed: onDeleteForever,
                    style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
