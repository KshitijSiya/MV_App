import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/core/utils/file_saver.dart' as saver;

class ExportService {
  static final _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ', decimalDigits: 0);

  // --- 1. EXCEL / CSV EXPORT ---
  static Future<saver.SaveFileResult> exportToCsv({
    required List<FestivalModel> festivals,
    required bool isYearly,
    required int year,
    required List<FestivalBillModel> bills,
    required List<FestivalFundModel> funds,
  }) async {
    final double globalTotalFunds = funds.fold(0.0, (sum, f) => sum + f.amount);
    final double globalCashSpent = bills
        .where((b) => !b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double globalPendingDues = bills
        .where((b) => b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double globalCashBalance = globalTotalFunds - globalCashSpent;

    final csvBuffer = StringBuffer();

    // Headers & Metadata
    csvBuffer.writeln('MV SYNC FINANCIAL REPORT');
    csvBuffer.writeln('Scope,${festivals.length == 1 ? 'Specific Festival' : 'Yearly Budget'}');
    csvBuffer.writeln('Year,$year');
    csvBuffer.writeln('Generated At,${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now())}');
    csvBuffer.writeln();

    // Global Summary Section
    csvBuffer.writeln('--- YEARLY SUMMARY ---');
    csvBuffer.writeln('Total Collections,Cash Spent,Dues Pending,Cash Balance');
    csvBuffer.writeln('$globalTotalFunds,$globalCashSpent,$globalPendingDues,$globalCashBalance');
    csvBuffer.writeln();

    // Grouping by Festival
    for (final festival in festivals) {
      final festBills = bills.where((b) => b.festivalId == festival.id).toList();
      final festFunds = funds.where((f) => f.festivalId == festival.id).toList();

      final double festTotalFunds = festFunds.fold(0.0, (sum, f) => sum + f.amount);
      final double festCashSpent = festBills
          .where((b) => !b.isReimbursement)
          .fold(0.0, (sum, b) => sum + b.totalAmount);
      final double festPendingDues = festBills
          .where((b) => b.isReimbursement)
          .fold(0.0, (sum, b) => sum + b.totalAmount);
      final double festCashBalance = festTotalFunds - festCashSpent;

      csvBuffer.writeln('==================================================');
      csvBuffer.writeln('FESTIVAL: ${_cleanCsvCell(festival.name)} ($year)');
      csvBuffer.writeln('==================================================');
      csvBuffer.writeln();

      // Festival Summary
      csvBuffer.writeln('--- SUMMARY: ${festival.name} ---');
      csvBuffer.writeln('Total Collections,Cash Spent,Dues Pending,Cash Balance');
      csvBuffer.writeln('$festTotalFunds,$festCashSpent,$festPendingDues,$festCashBalance');
      csvBuffer.writeln();

      // Collections Table
      final contributions = festFunds.where((f) => f.amount >= 0).toList();
      csvBuffer.writeln('--- COLLECTIONS: ${festival.name} ---');
      csvBuffer.writeln('Date,Received From,Handled By,Amount');
      for (final fund in contributions) {
        final dateStr = DateFormat('yyyy-MM-dd').format(fund.dateReceived);
        csvBuffer.writeln(
          '$dateStr,${_cleanCsvCell(fund.receivedFrom)},${_cleanCsvCell(fund.handledBy)},${fund.amount}'
        );
      }
      csvBuffer.writeln();

      // Refunds Table
      final refunds = festFunds.where((f) => f.amount < 0).toList();
      if (refunds.isNotEmpty) {
        csvBuffer.writeln('--- REFUNDS / PAID OUT: ${festival.name} ---');
        csvBuffer.writeln('Date,Refunded To,Handled By,Amount');
        for (final fund in refunds) {
          final dateStr = DateFormat('yyyy-MM-dd').format(fund.dateReceived);
          // Show as absolute value
          csvBuffer.writeln(
            '$dateStr,${_cleanCsvCell(fund.receivedFrom)},${_cleanCsvCell(fund.handledBy)},${fund.amount.abs()}'
          );
        }
        csvBuffer.writeln();
      }

      // Expenses Table
      csvBuffer.writeln('--- EXPENSES: ${festival.name} ---');
      csvBuffer.writeln('Date,Title,Paid By,Status,Amount,Receipt Link');
      for (final bill in festBills) {
        final dateStr = DateFormat('yyyy-MM-dd').format(bill.receiptDate);
        final statusStr = bill.isReimbursement ? 'Reimbursement Pending' : 'Paid from Fund';
        final receiptUrl = bill.receiptUrl ?? bill.imageUrl ?? '';
        csvBuffer.writeln(
          '$dateStr,${_cleanCsvCell(bill.title)},${_cleanCsvCell(bill.paidBy ?? '')},$statusStr,${bill.totalAmount},${_cleanCsvCell(receiptUrl)}'
        );
      }
      csvBuffer.writeln();
    }

    // Convert to bytes and save
    final bytes = utf8.encode(csvBuffer.toString());
    final filePrefix = isYearly ? 'yearly_budget' : festivals.first.name.toLowerCase().replaceAll(' ', '_');
    final fileName = '${filePrefix}_${year}_financials.csv';
    
    return await saver.saveFile(
      bytes: Uint8List.fromList(bytes),
      fileName: fileName,
      mimeType: 'text/csv',
    );
  }

  // --- 2. PDF REPORT EXPORT ---
  static Future<saver.SaveFileResult> exportToPdf({
    required List<FestivalModel> festivals,
    required bool isYearly,
    required int year,
    required List<FestivalBillModel> bills,
    required List<FestivalFundModel> funds,
    required bool detailed,
  }) async {
    final double globalTotalFunds = funds.fold(0.0, (sum, f) => sum + f.amount);
    final double globalCashSpent = bills
        .where((b) => !b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double globalPendingDues = bills
        .where((b) => b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double globalCashBalance = globalTotalFunds - globalCashSpent;

    final pdf = pw.Document();
    final font = pw.Font.helvetica();
    final boldFont = pw.Font.helveticaBold();

    // A. Page 1: Overall Summary Header (if yearly or has multiple festivals)
    if (isYearly) {
      pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Top branding
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('MV Sync Financial Report', style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700)),
                pw.Text(DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()), style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700)),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              isYearly ? 'Yearly Budget $year Financial Report' : '${festivals.first.name} $year Report',
              style: pw.TextStyle(font: boldFont, fontSize: 22, color: PdfColors.blue900),
            ),
            pw.Divider(thickness: 2, color: PdfColors.blue900),
            pw.SizedBox(height: 15),

            // Global Summary Card
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.blue900, width: 1.5),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                color: PdfColors.blue50,
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text('OVERALL YEAR SUMMARY', style: pw.TextStyle(font: boldFont, fontSize: 10, color: PdfColors.blue900)),
                  pw.SizedBox(height: 8),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _buildPdfSummaryItem(font, boldFont, 'Total Collections', _currencyFormat.format(globalTotalFunds)),
                      _buildPdfSummaryItem(font, boldFont, 'Remaining Cash', _currencyFormat.format(globalCashBalance), isBalance: true, balanceVal: globalCashBalance),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _buildPdfSummaryItem(font, boldFont, 'Cash Spent', _currencyFormat.format(globalCashSpent)),
                      _buildPdfSummaryItem(font, boldFont, 'Pending Dues', _currencyFormat.format(globalPendingDues), isRed: globalPendingDues > 0),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 25),

            // Table of Contents or Index
            pw.Text('Summary Index of Categories:', style: pw.TextStyle(font: boldFont, fontSize: 12)),
            pw.SizedBox(height: 6),
            ...festivals.map((fest) {
              final festFunds = funds.where((f) => f.festivalId == fest.id).toList();
              final festBills = bills.where((b) => b.festivalId == fest.id).toList();
              
              final double fTotal = festFunds.fold(0.0, (sum, f) => sum + f.amount);
              final double fSpent = festBills.where((b) => !b.isReimbursement).fold(0.0, (sum, b) => sum + b.totalAmount);
              
              return pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('- ${fest.name}', style: pw.TextStyle(font: boldFont, fontSize: 10)),
                    pw.Text('Collections: ${_currencyFormat.format(fTotal)}  |  Spent: ${_currencyFormat.format(fSpent)}', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey800)),
                  ],
                ),
              );
            }),
          ];
        },
      ),
    );
    }

    // B. Loop over each Festival to add its detailed blocks (Summary card, Collections table, Refunds table, Expenses table)
    for (final festival in festivals) {
      final festBills = bills.where((b) => b.festivalId == festival.id).toList();
      final festFunds = funds.where((f) => f.festivalId == festival.id).toList();

      final double festTotalFunds = festFunds.fold(0.0, (sum, f) => sum + f.amount);
      final double festCashSpent = festBills
          .where((b) => !b.isReimbursement)
          .fold(0.0, (sum, b) => sum + b.totalAmount);
      final double festPendingDues = festBills
          .where((b) => b.isReimbursement)
          .fold(0.0, (sum, b) => sum + b.totalAmount);
      final double festCashBalance = festTotalFunds - festCashSpent;

      // Group funds into contributions (>= 0) and refunds (< 0)
      final contributions = festFunds.where((f) => f.amount >= 0).toList();
      final refunds = festFunds.where((f) => f.amount < 0).toList();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (pw.Context context) {
            return [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Category Segment Details', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700)),
                  pw.Text('${festival.name} ($year)', style: pw.TextStyle(font: boldFont, fontSize: 9, color: PdfColors.blue800)),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                festival.name,
                style: pw.TextStyle(font: boldFont, fontSize: 20, color: PdfColors.blue900),
              ),
              pw.Divider(thickness: 1.5, color: PdfColors.blue900),
              pw.SizedBox(height: 12),

              // Summary Card for this festival
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300, width: 1),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                  color: PdfColors.grey100,
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                  children: [
                    _buildPdfSummaryItem(font, boldFont, 'Total Collected', _currencyFormat.format(festTotalFunds)),
                    _buildPdfSummaryItem(font, boldFont, 'Cash Spent', _currencyFormat.format(festCashSpent)),
                    _buildPdfSummaryItem(font, boldFont, 'Dues Pending', _currencyFormat.format(festPendingDues), isRed: festPendingDues > 0),
                    _buildPdfSummaryItem(font, boldFont, 'Remaining Balance', _currencyFormat.format(festCashBalance), isBalance: true, balanceVal: festCashBalance),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // Collections Table
              pw.Text('Contributions & Collections', style: pw.TextStyle(font: boldFont, fontSize: 12, color: PdfColors.blue800)),
              pw.SizedBox(height: 6),
              contributions.isEmpty
                  ? pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 8),
                      child: pw.Text('No contributions recorded.', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey600)),
                    )
                  : pw.TableHelper.fromTextArray(
                      headers: ['Date', 'Received From', 'Handled By', 'Amount'],
                      headerStyle: pw.TextStyle(font: boldFont, color: PdfColors.white, fontSize: 9),
                      headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
                      cellStyle: pw.TextStyle(font: font, fontSize: 8),
                      data: contributions.map((f) {
                        return [
                          DateFormat('yyyy-MM-dd').format(f.dateReceived),
                          f.receivedFrom,
                          f.handledBy,
                          _currencyFormat.format(f.amount)
                        ];
                      }).toList(),
                    ),
              pw.SizedBox(height: 16),

              // Refunds Table (Rendered only if there are refunds)
              if (refunds.isNotEmpty) ...[
                pw.Text('Refunds / Paid Out Dues', style: pw.TextStyle(font: boldFont, fontSize: 12, color: PdfColors.red800)),
                pw.SizedBox(height: 6),
                pw.TableHelper.fromTextArray(
                  headers: ['Date', 'Refunded To', 'Handled By', 'Amount'],
                  headerStyle: pw.TextStyle(font: boldFont, color: PdfColors.white, fontSize: 9),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.red800),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8),
                  data: refunds.map((f) {
                    return [
                      DateFormat('yyyy-MM-dd').format(f.dateReceived),
                      f.receivedFrom,
                      f.handledBy,
                      _currencyFormat.format(f.amount.abs()) // Absolute value
                    ];
                  }).toList(),
                ),
                pw.SizedBox(height: 16),
              ],

              // Expenses Table
              pw.Text('Expenses & Receipts List', style: pw.TextStyle(font: boldFont, fontSize: 12, color: PdfColors.blue800)),
              pw.SizedBox(height: 6),
              festBills.isEmpty
                  ? pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 8),
                      child: pw.Text('No expenses recorded.', style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey600)),
                    )
                  : pw.TableHelper.fromTextArray(
                      headers: ['Date', 'Title', 'Paid By', 'Status', 'Amount'],
                      headerStyle: pw.TextStyle(font: boldFont, color: PdfColors.white, fontSize: 9),
                      headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
                      cellStyle: pw.TextStyle(font: font, fontSize: 8),
                      data: festBills.map((b) {
                        final dateStr = DateFormat('yyyy-MM-dd').format(b.receiptDate);
                        final statusStr = b.isReimbursement ? 'Dues Pending' : 'Paid';
                        final hasImage = (b.receiptUrl != null && b.receiptUrl!.isNotEmpty) || (b.imageUrl != null && b.imageUrl!.isNotEmpty);
                        final titleStr = hasImage ? b.title : '${b.title} (No Receipt)';
                        return [dateStr, titleStr, b.paidBy ?? 'Unknown', statusStr, _currencyFormat.format(b.totalAmount)];
                      }).toList(),
                    ),
            ];
          },
        ),
      );

      // Detailed mode: append receipt attachments for this specific festival right after its tables
      if (detailed && festBills.isNotEmpty) {
        final festBillsWithImages = festBills.where((b) {
          final url = b.receiptUrl ?? b.imageUrl;
          return url != null && url.isNotEmpty;
        }).toList();

        if (festBillsWithImages.isNotEmpty) {
          // Page header spacer for receipts of this festival
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              margin: const pw.EdgeInsets.all(32),
              build: (pw.Context context) {
                return pw.Center(
                  child: pw.Column(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Text('Attachments Report', style: pw.TextStyle(font: font, fontSize: 12, color: PdfColors.grey700)),
                      pw.SizedBox(height: 8),
                      pw.Text('${festival.name} Receipt Attachments', style: pw.TextStyle(font: boldFont, fontSize: 20, color: PdfColors.blue900)),
                      pw.SizedBox(height: 15),
                      pw.Text(
                        'The following pages display receipt images for ${festival.name} expenses. Tap or scan link elements inside the sheet to verify receipts online.',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey800),
                      ),
                    ],
                  ),
                );
              },
            ),
          );

          // Render receipt images, 2 per page in half-page slots with smart auto-rotation
          for (int i = 0; i < festBillsWithImages.length; i += 2) {
            final bill1 = festBillsWithImages[i];
            final bill2 = (i + 1 < festBillsWithImages.length) ? festBillsWithImages[i + 1] : null;

            final Uint8List? rawBytes1 = await _downloadImageBytes(bill1.receiptUrl ?? bill1.imageUrl ?? '');
            final Uint8List? imageBytes1 = _processAndAutoRotateImage(rawBytes1);

            Uint8List? imageBytes2;
            if (bill2 != null) {
              final Uint8List? rawBytes2 = await _downloadImageBytes(bill2.receiptUrl ?? bill2.imageUrl ?? '');
              imageBytes2 = _processAndAutoRotateImage(rawBytes2);
            }

            pdf.addPage(
              pw.Page(
                pageFormat: PdfPageFormat.a4,
                margin: const pw.EdgeInsets.all(28),
                build: (pw.Context context) {
                  return pw.Column(
                    children: [
                      pw.Expanded(
                        child: _buildReceiptCard(
                          bill: bill1,
                          imageBytes: imageBytes1,
                          font: font,
                          boldFont: boldFont,
                        ),
                      ),
                      if (bill2 != null) ...[
                        pw.SizedBox(height: 12),
                        pw.Divider(color: PdfColors.grey300, thickness: 0.5),
                        pw.SizedBox(height: 12),
                        pw.Expanded(
                          child: _buildReceiptCard(
                            bill: bill2,
                            imageBytes: imageBytes2,
                            font: font,
                            boldFont: boldFont,
                          ),
                        ),
                      ] else ...[
                        pw.Expanded(child: pw.SizedBox.shrink()),
                      ],
                    ],
                  );
                },
              ),
            );
          }
        }
      }
    }

    // Save PDF
    final bytes = await pdf.save();
    final filePrefix = isYearly ? 'yearly_budget' : festivals.first.name.toLowerCase().replaceAll(' ', '_');
    final fileName = '${filePrefix}_${year}_${detailed ? 'detailed' : 'summary'}_statement.pdf';
    
    return await saver.saveFile(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'application/pdf',
    );
  }

  static pw.Widget _buildReceiptCard({
    required FestivalBillModel bill,
    required Uint8List? imageBytes,
    required pw.Font font,
    required pw.Font boldFont,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                'Receipt: ${bill.title}',
                style: pw.TextStyle(font: boldFont, fontSize: 11, color: PdfColors.blue900),
                maxLines: 1,
              ),
            ),
            pw.Text(
              _currencyFormat.format(bill.totalAmount),
              style: pw.TextStyle(font: boldFont, fontSize: 11, color: PdfColors.blue900),
            ),
          ],
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          'Date: ${DateFormat.yMMMd().format(bill.receiptDate)} | Paid By: ${bill.paidBy ?? 'Unknown'}',
          style: pw.TextStyle(font: font, fontSize: 8.5, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 6),
        pw.Expanded(
          child: pw.Container(
            width: double.infinity,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: imageBytes != null
                ? pw.Image(
                    pw.MemoryImage(imageBytes),
                    fit: pw.BoxFit.contain,
                  )
                : pw.Center(
                    child: pw.Text(
                      'Could not download receipt image (CORS or network restriction). Link: ${bill.receiptUrl ?? bill.imageUrl}',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.red800),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  static Uint8List? _processAndAutoRotateImage(Uint8List? rawBytes) {
    if (rawBytes == null || rawBytes.isEmpty) return null;
    try {
      final img.Image? decoded = img.decodeImage(rawBytes);
      if (decoded != null && decoded.height > decoded.width) {
        // Auto-rotate 90 degrees clockwise for portrait photos so they span landscape width
        final img.Image rotated = img.copyRotate(decoded, angle: 90);
        return Uint8List.fromList(img.encodeJpg(rotated, quality: 85));
      }
    } catch (e) {
      print('Image auto-rotation failed: $e');
    }
    return rawBytes;
  }

  // --- 3. HELPER METHODS ---
  
  // Format summary layout cells inside PDF
  static pw.Widget _buildPdfSummaryItem(
    pw.Font font,
    pw.Font boldFont,
    String label,
    String value, {
    bool isBalance = false,
    double balanceVal = 0,
    bool isRed = false,
  }) {
    PdfColor amtColor = PdfColors.black;
    if (isBalance) {
      amtColor = balanceVal >= 0 ? PdfColors.green700 : PdfColors.red700;
    } else if (isRed) {
      amtColor = PdfColors.red700;
    }

    return pw.Column(
      children: [
        pw.Text(
          value,
          style: pw.TextStyle(font: boldFont, fontSize: 13, color: amtColor),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          label,
          style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.grey800),
        ),
      ],
    );
  }

  // Escape special CSV cell quotes or commas
  static String _cleanCsvCell(String val) {
    if (val.contains(',') || val.contains('"') || val.contains('\n')) {
      return '"${val.replaceAll('"', '""')}"';
    }
    return val;
  }

  // Download Cloudinary receipt image bytes safely. Uses width-400 compression URL path dynamically.
  static Future<Uint8List?> _downloadImageBytes(String url) async {
    if (url.isEmpty) return null;
    
    // Inject width-400 constraint dynamically to reduce file size and speed up fetches
    String finalUrl = url;
    if (url.contains('cloudinary.com') && url.contains('/upload/')) {
      finalUrl = url.replaceAll('/upload/', '/upload/w_400,c_limit/');
    }

    try {
      var response = await http.get(Uri.parse(finalUrl)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        return response.bodyBytes;
      } else if (finalUrl != url) {
        // Fallback: If transformed url fails (e.g. 400 bad request from Cloudinary preset restrictions), try original url
        response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          return response.bodyBytes;
        }
      }
    } catch (e) {
      // Gracefully catch CORS or network lookup errors so document generation does not fail
      print('Failed to download image from $finalUrl: $e');
    }
    return null;
  }
}
