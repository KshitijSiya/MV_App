// lib/features/finance/screens/bill_log_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mv_app/features/finance/models/bill_log_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

/// Screen to display audit log/history for a bill
/// Shows who created, edited, deleted the bill and when
class BillLogScreen extends StatelessWidget {
  final String festivalId;
  final String billId;
  final String billTitle;

  const BillLogScreen({
    super.key,
    required this.festivalId,
    required this.billId,
    required this.billTitle,
  });

  /// Format action name for display
  /// created → "Created"
  /// edited → "Edited"
  /// deleted → "Deleted"
  String _formatAction(String action) {
    if (action == 'reimbursement_settled') return 'Reimbursed';
    return action[0].toUpperCase() + action.substring(1);
  }

  /// Format DateTime to readable format
  /// Feb 28, 2026 at 2:30 PM
  String _formatDateTime(DateTime dateTime) {
    final dateFormat = DateFormat('MMM d, yyyy');
    final timeFormat = DateFormat('h:mm a');
    return '${dateFormat.format(dateTime)} at ${timeFormat.format(dateTime)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('$billTitle - Log'),
        centerTitle: true,
      ),
      body: StreamBuilder<List<BillLogModel>>(
        stream: FinanceService().getFestivalBillLogsStream(festivalId: festivalId, billId: billId),
        builder: (context, snapshot) {
          // Loading state
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Error state
          if (snapshot.hasError) {
            return Center(
              child: Text('Error loading log: ${snapshot.error}'),
            );
          }

          // No data
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(
              child: Text('No log entries found'),
            );
          }

          final logs = snapshot.data!;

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
                      // Action and Username
                      Row(
                        children: [
                          // Action badge with color
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _getActionColor(log.action),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _formatAction(log.action),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Username
                          Expanded(
                            child: Text(
                              'by ${log.changedByUsername}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Date and Time
                      Text(
                        _formatDateTime(log.timestamp),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.grey[600],
                            ),
                      ),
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

  /// Get badge color based on action type
  Color _getActionColor(String action) {
    switch (action) {
      case 'created':
        return Colors.green;
      case 'edited':
        return Colors.blue;
      case 'deleted':
        return Colors.red;
      case 'reimbursement_settled':
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }
}
