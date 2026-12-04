// lib/features/finance/screens/dashboard/export_dialog.dart

import 'package:flutter/material.dart';
import 'package:mv_app/core/utils/file_saver.dart' as saver;
import 'package:mv_app/core/utils/shared_stream.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/export_service.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

final FinanceService _financeService = FinanceService();

/// Export a yearly or one-festival report as PDF or CSV (everyone). Uses the
/// dashboard's already-open year streams.
void showExportDialog(
  BuildContext context, {
  required SharedStream<List<FestivalModel>> festivalsStream,
  required SharedStream<List<FestivalFundModel>> yearFundsStream,
  required int selectedYear,
}) async {
  final scaffoldContext = ScaffoldMessenger.of(context);

  // Fetch active festivals list first
  final festivals = await festivalsStream.stream.first;
  if (!context.mounted) return;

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

                            final yearlyFunds = await yearFundsStream.stream.first;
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
                                year: selectedYear,
                                bills: allBills,
                                funds: allFunds,
                                detailed: selectedDetail == 'detailed',
                              );
                            } else {
                              exportResult = await ExportService.exportToCsv(
                                festivals: festivals,
                                isYearly: true,
                                year: selectedYear,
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
                                year: selectedYear,
                                bills: fBills,
                                funds: fFunds,
                                detailed: selectedDetail == 'detailed',
                              );
                            } else {
                              exportResult = await ExportService.exportToCsv(
                                festivals: [targetFest],
                                isYearly: false,
                                year: selectedYear,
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

/// "Open" / "Share" sheet after an export.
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
