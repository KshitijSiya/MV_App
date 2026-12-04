// lib/features/finance/screens/entry_log_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/log_entry_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

/// The audit log of one receipt or collection (or, from T10, a festival):
/// who added, edited, deleted, restored or settled it, and when.
class EntryLogScreen extends StatefulWidget {
  /// `festivals/{f}/bills/{b}`, `festivals/{f}/funds/{c}` or `festivals/{f}`.
  final String parentPath;
  final String title;

  const EntryLogScreen({
    super.key,
    required this.parentPath,
    required this.title,
  });

  /// Log of a receipt.
  factory EntryLogScreen.receipt({Key? key, required String festivalId, required String billId, required String title}) =>
      EntryLogScreen(key: key, parentPath: 'festivals/$festivalId/bills/$billId', title: title);

  /// Log of a collection.
  factory EntryLogScreen.collection({Key? key, required String festivalId, required String fundId, required String title}) =>
      EntryLogScreen(key: key, parentPath: 'festivals/$festivalId/funds/$fundId', title: title);

  /// Log of a festival: lock and unlock events with reasons (T10).
  factory EntryLogScreen.festival({Key? key, required String festivalId, required String title}) =>
      EntryLogScreen(key: key, parentPath: 'festivals/$festivalId', title: title);

  @override
  State<EntryLogScreen> createState() => _EntryLogScreenState();
}

class _EntryLogScreenState extends State<EntryLogScreen> {
  late final Stream<List<LogEntryModel>> _logs = FinanceService().getLogsStream(widget.parentPath);

  static final _dateFormat = DateFormat('MMM d, yyyy');
  static final _timeFormat = DateFormat('h:mm a');

  String _formatDateTime(DateTime dateTime) =>
      '${_dateFormat.format(dateTime)} at ${_timeFormat.format(dateTime)}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.title} - Log'),
        centerTitle: true,
      ),
      body: StreamBuilder<List<LogEntryModel>>(
        stream: _logs,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load the log. Please try again.'));
          }
          final logs = snapshot.data ?? [];
          if (logs.isEmpty) {
            return const Center(child: Text('No log entries found'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: logs.length,
            itemBuilder: (context, index) {
              final log = logs[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: log.color,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              log.label,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'by ${log.changedByUsername}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _formatDateTime(log.timestamp),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                      ),
                      if (log.reason != null && log.reason!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Reason: ${log.reason}', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
