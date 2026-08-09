import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/core/utils/file_saver.dart' as saver;

class ExportService {
  static final _currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ', decimalDigits: 0);

  // --- 1. EXCEL / CSV EXPORT ---
  static Future<void> exportToCsv({
    required String festivalName,
    required int year,
    required List<FestivalBillModel> bills,
    required List<FestivalFundModel> funds,
  }) async {
    final double totalFunds = funds.fold(0.0, (sum, f) => sum + f.amount);
    final double cashSpent = bills
        .where((b) => !b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double pendingDues = bills
        .where((b) => b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double cashBalance = totalFunds - cashSpent;

    final csvBuffer = StringBuffer();

    // Headers & Metadata
    csvBuffer.writeln('MV SYNC FINANCIAL REPORT');
    csvBuffer.writeln('Festival Name,${_cleanCsvCell(festivalName)}');
    csvBuffer.writeln('Year,$year');
    csvBuffer.writeln('Generated At,${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now())}');
    csvBuffer.writeln();

    // Summary Section
    csvBuffer.writeln('--- SUMMARY ---');
    csvBuffer.writeln('Total Collections,Cash Spent,Dues Pending,Cash Balance');
    csvBuffer.writeln('$totalFunds,$cashSpent,$pendingDues,$cashBalance');
    csvBuffer.writeln();

    // Collections Section
    csvBuffer.writeln('--- COLLECTIONS ---');
    csvBuffer.writeln('Date,Received From,Handled By,Amount,Type');
    for (final fund in funds) {
      final dateStr = DateFormat('yyyy-MM-dd').format(fund.dateReceived);
      final typeStr = fund.amount < 0 ? 'Refund' : 'Contribution';
      csvBuffer.writeln(
        '$dateStr,${_cleanCsvCell(fund.receivedFrom)},${_cleanCsvCell(fund.handledBy)},${fund.amount},$typeStr'
      );
    }
    csvBuffer.writeln();

    // Expenses Section
    csvBuffer.writeln('--- EXPENSES ---');
    csvBuffer.writeln('Date,Title,Paid By,Status,Amount,Receipt Link');
    for (final bill in bills) {
      final dateStr = DateFormat('yyyy-MM-dd').format(bill.receiptDate);
      final statusStr = bill.isReimbursement ? 'Reimbursement Pending' : 'Paid from Fund';
      final receiptUrl = bill.receiptUrl ?? bill.imageUrl ?? '';
      csvBuffer.writeln(
        '$dateStr,${_cleanCsvCell(bill.title)},${_cleanCsvCell(bill.paidBy ?? '')},$statusStr,${bill.totalAmount},${_cleanCsvCell(receiptUrl)}'
      );
    }

    // Convert to bytes and save
    final bytes = utf8.encode(csvBuffer.toString());
    final fileName = '${festivalName.toLowerCase().replaceAll(' ', '_')}_${year}_financials.csv';
    
    await saver.saveFile(
      bytes: Uint8List.fromList(bytes),
      fileName: fileName,
      mimeType: 'text/csv',
    );
  }

  // --- 2. PDF REPORT EXPORT ---
  static Future<void> exportToPdf({
    required String festivalName,
    required int year,
    required List<FestivalBillModel> bills,
    required List<FestivalFundModel> funds,
    required bool detailed,
  }) async {
    final double totalFunds = funds.fold(0.0, (sum, f) => sum + f.amount);
    final double cashSpent = bills
        .where((b) => !b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double pendingDues = bills
        .where((b) => b.isReimbursement)
        .fold(0.0, (sum, b) => sum + b.totalAmount);
    final double cashBalance = totalFunds - cashSpent;

    final pdf = pw.Document();

    // Fetch helper fonts for PDF rendering if custom styles are needed (Standard Helvetica fallback works fine)
    final font = pw.Font.helvetica();
    final boldFont = pw.Font.helveticaBold();

    // 1. Add Main Statement Page (Summary + Collections + Expenses Tables)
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
                pw.Text(
                  'MV Sync Statement',
                  style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700),
                ),
                pw.Text(
                  DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
                  style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              '$festivalName $year Financial Report',
              style: pw.TextStyle(font: boldFont, fontSize: 22, color: PdfColors.blue900),
            ),
            pw.Divider(thickness: 2, color: PdfColors.blue900),
            pw.SizedBox(height: 15),

            // Summary Card Layout
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300, width: 1),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                color: PdfColors.grey100,
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _buildPdfSummaryItem(font, boldFont, 'Total Collections', _currencyFormat.format(totalFunds)),
                      _buildPdfSummaryItem(font, boldFont, 'Cash Balance', _currencyFormat.format(cashBalance), isBalance: true, balanceVal: cashBalance),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _buildPdfSummaryItem(font, boldFont, 'Cash Spent', _currencyFormat.format(cashSpent)),
                      _buildPdfSummaryItem(font, boldFont, 'Pending Dues', _currencyFormat.format(pendingDues), isRed: pendingDues > 0),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // Collections Table
            pw.Text(
              'Collections & Contributions',
              style: pw.TextStyle(font: boldFont, fontSize: 14, color: PdfColors.blue800),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Received From', 'Handled By', 'Amount'],
              headerStyle: pw.TextStyle(font: boldFont, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
              cellStyle: pw.TextStyle(font: font, fontSize: 9),
              data: funds.map((f) {
                final dateStr = DateFormat('yyyy-MM-dd').format(f.dateReceived);
                final amtStr = f.amount < 0 ? '- ${_currencyFormat.format(f.amount.abs())}' : _currencyFormat.format(f.amount);
                return [dateStr, f.receivedFrom, f.handledBy, amtStr];
              }).toList(),
            ),
            pw.SizedBox(height: 25),

            // Expenses Table
            pw.Text(
              'Expenses & Receipts',
              style: pw.TextStyle(font: boldFont, fontSize: 14, color: PdfColors.blue800),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Title', 'Paid By', 'Status', 'Amount'],
              headerStyle: pw.TextStyle(font: boldFont, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
              cellStyle: pw.TextStyle(font: font, fontSize: 9),
              data: bills.map((b) {
                final dateStr = DateFormat('yyyy-MM-dd').format(b.receiptDate);
                final statusStr = b.isReimbursement ? 'Dues Pending' : 'Paid';
                return [dateStr, b.title, b.paidBy ?? 'Unknown', statusStr, _currencyFormat.format(b.totalAmount)];
              }).toList(),
            ),
          ];
        },
      ),
    );

    // 2. Add Detailed Receipts Section (appends dynamic images on new pages)
    if (detailed && bills.isNotEmpty) {
      final billsWithImages = bills.where((b) {
        final url = b.receiptUrl ?? b.imageUrl;
        return url != null && url.isNotEmpty;
      }).toList();

      if (billsWithImages.isNotEmpty) {
        // App Header for Receipts list
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(32),
            build: (pw.Context context) {
              return pw.Center(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text('MV Sync Report Details', style: pw.TextStyle(font: font, fontSize: 14, color: PdfColors.grey700)),
                    pw.SizedBox(height: 10),
                    pw.Text('Receipt Attachments', style: pw.TextStyle(font: boldFont, fontSize: 24, color: PdfColors.blue900)),
                    pw.SizedBox(height: 15),
                    pw.Text(
                      'This section contains receipt image attachments for the verified bills. All images are downloaded dynamically from secure cloud storage.',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(font: font, fontSize: 12, color: PdfColors.grey800),
                    ),
                  ],
                ),
              );
            },
          ),
        );

        // Fetch and append images 2 per page to keep structure elegant
        for (int i = 0; i < billsWithImages.length; i += 2) {
          final bill1 = billsWithImages[i];
          final bill2 = (i + 1 < billsWithImages.length) ? billsWithImages[i + 1] : null;

          final Uint8List? imageBytes1 = await _downloadImageBytes(bill1.receiptUrl ?? bill1.imageUrl ?? '');
          final Uint8List? imageBytes2 = bill2 != null
              ? await _downloadImageBytes(bill2.receiptUrl ?? bill2.imageUrl ?? '')
              : null;

          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              margin: const pw.EdgeInsets.all(32),
              build: (pw.Context context) {
                return pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Item 1
                    pw.Text(
                      'Receipt: ${bill1.title} (${_currencyFormat.format(bill1.totalAmount)})',
                      style: pw.TextStyle(font: boldFont, fontSize: 12, color: PdfColors.blue900),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Date: ${DateFormat.yMMMd().format(bill1.receiptDate)} | Paid By: ${bill1.paidBy ?? 'Unknown'}',
                      style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Container(
                      height: 280,
                      width: double.infinity,
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey300),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: imageBytes1 != null
                          ? pw.Image(pw.MemoryImage(imageBytes1), fit: pw.BoxFit.contain)
                          : pw.Center(
                              child: pw.Text(
                                'Could not download receipt image (CORS or network restriction). Link: ${bill1.receiptUrl ?? bill1.imageUrl}',
                                textAlign: pw.TextAlign.center,
                                style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.red800),
                              ),
                            ),
                    ),
                    pw.SizedBox(height: 20),
                    pw.Divider(color: PdfColors.grey400),
                    pw.SizedBox(height: 10),

                    // Item 2 (Optional)
                    if (bill2 != null) ...[
                      pw.Text(
                        'Receipt: ${bill2.title} (${_currencyFormat.format(bill2.totalAmount)})',
                        style: pw.TextStyle(font: boldFont, fontSize: 12, color: PdfColors.blue900),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Date: ${DateFormat.yMMMd().format(bill2.receiptDate)} | Paid By: ${bill2.paidBy ?? 'Unknown'}',
                        style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Container(
                        height: 280,
                        width: double.infinity,
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: PdfColors.grey300),
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                        ),
                        child: imageBytes2 != null
                            ? pw.Image(pw.MemoryImage(imageBytes2), fit: pw.BoxFit.contain)
                            : pw.Center(
                                child: pw.Text(
                                  'Could not download receipt image (CORS or network restriction). Link: ${bill2.receiptUrl ?? bill2.imageUrl}',
                                  textAlign: pw.TextAlign.center,
                                  style: pw.TextStyle(font: font, fontSize: 8, color: PdfColors.red800),
                                ),
                              ),
                      ),
                    ],
                  ],
                );
              },
            ),
          );
        }
      }
    }

    // Save PDF
    final bytes = await pdf.save();
    final fileName = '${festivalName.toLowerCase().replaceAll(' ', '_')}_${year}_statement.pdf';
    
    await saver.saveFile(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'application/pdf',
    );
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
          style: pw.TextStyle(font: boldFont, fontSize: 14, color: amtColor),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          label,
          style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey800),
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
      final response = await http.get(Uri.parse(finalUrl)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      // Gracefully catch CORS or network lookup errors so document generation does not fail
      print('Failed to download image from $finalUrl: $e');
    }
    return null;
  }
}
