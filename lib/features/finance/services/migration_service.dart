import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/models/festival_fund_model.dart';
import 'package:mv_app/features/finance/models/festival_bill_model.dart';
import 'package:mv_app/features/finance/models/bill_log_model.dart';

class MigrationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Check if migration has already run (i.e. 'festivals' collection has documents)
  Future<bool> isMigrationComplete() async {
    final snapshot = await _firestore.collection('festivals').limit(1).get();
    return snapshot.docs.isNotEmpty;
  }

  /// Run migration from old collections to the new v3.0 Nested Tree collections
  Future<void> runMigration() async {
    // 1. Check if already migrated
    final alreadyDone = await isMigrationComplete();
    if (alreadyDone) {
      return;
    }

    final batch = _firestore.batch();
    final now = DateTime.now();

    // 2. Fetch all old bill categories
    final oldCategoriesSnapshot = await _firestore
        .collection('bill_categories')
        .where('isDeleted', isEqualTo: false)
        .get();

    // Keep a list of newly migrated festivals to match funds with later
    final List<FestivalModel> migratedFestivals = [];

    for (var catDoc in oldCategoriesSnapshot.docs) {
      final data = catDoc.data();
      final catId = catDoc.id;
      final name = data['name'] ?? '';
      final year = data['year'] ?? now.year;
      final createdBy = data['createdBy'] ?? '';
      
      final createdAt = data['createdAt'] != null
          ? (data['createdAt'] as Timestamp).toDate()
          : now;

      // Define estimated active range (e.g. 1 week before and after creation)
      final startDate = createdAt.subtract(const Duration(days: 7));
      final endDate = createdAt.add(const Duration(days: 7));

      final festival = FestivalModel(
        id: catId,
        name: name,
        year: year,
        type: name.toLowerCase().contains('ganpati') ? 'advanced' : 'simple',
        startDate: startDate,
        endDate: endDate,
        isDeleted: false,
        createdBy: createdBy,
        createdAt: createdAt,
      );

      migratedFestivals.add(festival);

      // Write Festival doc to root 'festivals' collection
      final newFestRef = _firestore.collection('festivals').doc(catId);
      newFestRef.set(festival.toMap()); // Written immediately so sub-collection references are valid

      // 3. Migrate bills inside this category
      final oldBillsSnapshot = await _firestore
          .collection('bill_categories')
          .doc(catId)
          .collection('bills')
          .where('isDeleted', isEqualTo: false)
          .get();

      for (var billDoc in oldBillsSnapshot.docs) {
        final billData = billDoc.data();
        final billId = billDoc.id;
        
        final dynamic amountValue = billData['totalAmount'] ?? 0;
        final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();

        final bill = FestivalBillModel(
          id: billId,
          festivalId: catId,
          title: billData['title'] ?? '',
          totalAmount: amount,
          receiptDate: (billData['receiptDate'] as Timestamp).toDate(),
          description: billData['description'] ?? '',
          createdBy: billData['createdBy'] ?? '',
          receiptUrl: billData['receiptUrl'],
          storagePath: billData['storagePath'],
          imageUrl: billData['imageUrl'],
          isDeleted: billData['isDeleted'] ?? false,
          year: billData['year'] ?? (billData['receiptDate'] as Timestamp).toDate().year,
          createdAt: billData['createdAt'] != null
              ? (billData['createdAt'] as Timestamp).toDate()
              : (billData['receiptDate'] as Timestamp).toDate(),
          updatedAt: billData['updatedAt'] != null
              ? (billData['updatedAt'] as Timestamp).toDate()
              : (billData['receiptDate'] as Timestamp).toDate(),
          lastEditedBy: billData['lastEditedBy'],
          paidBy: billData['paidBy'],
          isReimbursement: billData['isReimbursement'] ?? false,
        );

        // Write bill to nested sub-collection: festivals/{festivalId}/bills/{billId}
        final newBillRef = _firestore
            .collection('festivals')
            .doc(catId)
            .collection('bills')
            .doc(billId);
        
        batch.set(newBillRef, bill.toMap());
      }
    }

    // 4. Migrate old bill logs to the new nested sub-collections: festivals/{festivalId}/bills/{billId}/logs/{logId}
    final oldLogsSnapshot = await _firestore.collection('bill_logs').get();
    for (var logDoc in oldLogsSnapshot.docs) {
      final logData = logDoc.data();
      final logId = logDoc.id;
      final billId = logData['billId'] ?? '';
      final categoryId = logData['categoryId'] ?? '';

      if (billId.isNotEmpty && categoryId.isNotEmpty) {
        final log = BillLogModel(
          id: logId,
          billId: billId,
          categoryId: categoryId,
          action: logData['action'] ?? '',
          changedBy: logData['changedBy'] ?? '',
          changedByUsername: logData['changedByUsername'] ?? '',
          timestamp: logData['timestamp'] != null 
              ? (logData['timestamp'] as Timestamp).toDate() 
              : now,
        );

        // Save log nested inside the specific bill it targets: festivals/{festivalId}/bills/{billId}/logs/{logId}
        final newLogRef = _firestore
            .collection('festivals')
            .doc(categoryId)
            .collection('bills')
            .doc(billId)
            .collection('logs')
            .doc(logId);

        batch.set(newLogRef, log.toMap());
      }
    }

    // 5. Fetch all old funds
    final oldFundsSnapshot = await _firestore
        .collection('funds')
        .where('isDeleted', isEqualTo: false)
        .get();

    for (var fundDoc in oldFundsSnapshot.docs) {
      final fundData = fundDoc.data();
      final fundId = fundDoc.id;
      final fundCategoryRaw = fundData['category'] as String? ?? 'General';
      final fundCategoryLower = fundCategoryRaw.toLowerCase();
      final fundYear = fundData['year'] ?? now.year;

      // Smart Matching Logic:
      // Try to find a migrated festival in the same year where:
      // - The festival name exactly matches the fund category, OR
      // - The festival name contains the fund category (e.g. "Holi 2026" contains "Holi"), OR
      // - The fund category contains the festival name.
      String matchedFestivalId = '';
      for (var festival in migratedFestivals) {
        final festNameLower = festival.name.toLowerCase();
        if (festival.year == fundYear &&
            (festNameLower == fundCategoryLower ||
             festNameLower.contains(fundCategoryLower) ||
             fundCategoryLower.contains(festNameLower))) {
          matchedFestivalId = festival.id;
          break;
        }
      }

      // If still no match, create a fallback festival with the category name
      if (matchedFestivalId.isEmpty) {
        final fallbackId = _firestore.collection('festivals').doc().id;

        final fallbackFestival = FestivalModel(
          id: fallbackId,
          name: fundCategoryRaw,
          year: fundYear,
          type: 'simple',
          startDate: now.subtract(const Duration(days: 30)),
          endDate: now.add(const Duration(days: 30)),
          isDeleted: false,
          createdBy: fundData['createdBy'] ?? '',
          createdAt: now,
        );

        await _firestore.collection('festivals').doc(fallbackId).set(fallbackFestival.toMap());
        migratedFestivals.add(fallbackFestival);
        matchedFestivalId = fallbackId;
      }

      final dynamic amountValue = fundData['amount'] ?? 0;
      final int amount = amountValue is int ? amountValue : (amountValue as num).toInt();

      final festivalFund = FestivalFundModel(
        id: fundId,
        festivalId: matchedFestivalId,
        amount: amount,
        dateReceived: (fundData['dateReceived'] as Timestamp).toDate(),
        year: fundYear,
        createdBy: fundData['createdBy'] ?? '',
        isDeleted: fundData['isDeleted'] ?? false,
        createdAt: fundData['createdAt'] != null
            ? (fundData['createdAt'] as Timestamp).toDate()
            : (fundData['dateReceived'] as Timestamp).toDate(),
        updatedAt: fundData['updatedAt'] != null
            ? (fundData['updatedAt'] as Timestamp).toDate()
            : (fundData['dateReceived'] as Timestamp).toDate(),
        lastEditedBy: fundData['lastEditedBy'],
        receivedFrom: fundData['receivedFrom'] ?? 'Unknown',
        handledBy: fundData['handledBy'] ?? 'Unknown',
      );

      // Write fund to nested sub-collection: festivals/{festivalId}/funds/{fundId}
      final newFundRef = _firestore
          .collection('festivals')
          .doc(matchedFestivalId)
          .collection('funds')
          .doc(fundId);

      batch.set(newFundRef, festivalFund.toMap());
    }

    // Commit all bills, funds, and logs in batches
    await batch.commit();
  }
}
