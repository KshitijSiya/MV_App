// lib/features/admin/services/trash_maintenance.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/firestore_writer.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/utils/firestore_time.dart';
import 'package:mv_app/features/finance/models/festival_model.dart';
import 'package:mv_app/features/finance/services/finance_service.dart';

/// The 30-day Trash purge, run by the **Admin's app** at most once a day
/// (D24, T09). There is no server code on the free plan, so this is the only
/// place it can run.
///
/// [runIfDue] is called by `MainShell` once the role has loaded as Admin. It
/// runs in the background (no UI), and any failure is only logged: it simply
/// tries again on the next app start, or the next day.
class TrashMaintenance {
  TrashMaintenance._();

  static const GetOptions _server = GetOptions(source: Source.server);
  static bool _startedThisRun = false;

  static Future<void> runIfDue() async {
    if (_startedThisRun) return;
    _startedThisRun = true;
    try {
      await _run(FirebaseFirestore.instance, FinanceService());
    } catch (e, st) {
      debugPrint('TrashMaintenance failed (will retry next time): $e\n$st');
    }
  }

  static Future<void> _run(FirebaseFirestore db, FinanceService finance) async {
    if (!await isServerReachable()) return;

    final maintenanceRef = db.collection('app_config').doc('maintenance');
    final maintenance = await maintenanceRef.get(_server);
    final lastPurgeAt = readTimeOrNull(maintenance.data()?['lastPurgeAt']);
    final now = DateTime.now();
    if (lastPurgeAt != null && !_isBeforeToday(lastPurgeAt, now)) return;

    final deletedFestivalIds = await _backfillOldDeletes(db);
    await _purgeExpired(db, finance, now, deletedFestivalIds);

    await commitWrites(db, (w) => w.set(maintenanceRef, {'lastPurgeAt': FieldValue.serverTimestamp()}));
    debugPrint('TrashMaintenance: done');
  }

  static bool _isBeforeToday(DateTime t, DateTime now) =>
      DateTime(t.year, t.month, t.day).isBefore(DateTime(now.year, now.month, now.day));

  /// Items deleted before T09 have no `deletedAt` and/or `deleteReason`.
  /// Give them `deletedAt = now` (so they get the full 30 days) and a reason:
  /// 'festival' when their festival is deleted, otherwise 'individual'.
  /// These are few, so reading every deleted item once a day is cheap.
  /// Returns the ids of festivals currently in Trash.
  static Future<Set<String>> _backfillOldDeletes(FirebaseFirestore db) async {
    final steps = <WriteStep>[];

    final festivals = await db.collection('festivals').where('isDeleted', isEqualTo: true).get(_server);
    final deletedFestivalIds = {for (final d in festivals.docs) d.id};
    for (final doc in festivals.docs) {
      if (doc.data()['deletedAt'] == null) {
        steps.add(WriteStep(1, (w) => w.update(doc.reference, {'deletedAt': FieldValue.serverTimestamp()})));
      }
    }

    for (final sub in ['bills', 'funds']) {
      final items = await db.collectionGroup(sub).where('isDeleted', isEqualTo: true).get(_server);
      for (final doc in items.docs) {
        if (!doc.reference.path.startsWith('festivals/')) continue;
        final data = doc.data();
        final update = <String, dynamic>{};
        if (data['deletedAt'] == null) update['deletedAt'] = FieldValue.serverTimestamp();
        if (data['deleteReason'] == null) {
          final festivalId = doc.reference.parent.parent!.id;
          update['deleteReason'] =
              deletedFestivalIds.contains(festivalId) ? DeleteReason.festival : DeleteReason.individual;
        }
        if (update.isNotEmpty) steps.add(WriteStep(1, (w) => w.update(doc.reference, update)));
      }
    }

    if (steps.isNotEmpty) {
      debugPrint('TrashMaintenance: backfilling ${steps.length} old deleted item(s)');
      await commitInChunks(db, steps);
    }
    return deletedFestivalIds;
  }

  /// Permanently deletes festivals, receipts and collections deleted more
  /// than [AppLimits.trashRetentionDays] days ago, with everything under them.
  static Future<void> _purgeExpired(
    FirebaseFirestore db,
    FinanceService finance,
    DateTime now,
    Set<String> deletedFestivalIds,
  ) async {
    final cutoff = Timestamp.fromDate(now.subtract(const Duration(days: AppLimits.trashRetentionDays)));

    final festivals = await db
        .collection('festivals')
        .where('isDeleted', isEqualTo: true)
        .where('deletedAt', isLessThan: cutoff)
        .get(_server);
    final purgedFestivalIds = <String>{};
    for (final doc in festivals.docs) {
      await finance.purgeFestival(doc.id);
      purgedFestivalIds.add(doc.id);
    }

    for (final sub in ['bills', 'funds']) {
      final items = await db
          .collectionGroup(sub)
          .where('isDeleted', isEqualTo: true)
          .where('deletedAt', isLessThan: cutoff)
          .get(_server);
      for (final doc in items.docs) {
        if (!doc.reference.path.startsWith('festivals/')) continue;
        final festivalId = doc.reference.parent.parent!.id;
        // Already gone with its festival above.
        if (purgedFestivalIds.contains(festivalId)) continue;
        // Deleted with a festival still in Trash: it goes (or comes back)
        // together with that festival, never on its own.
        if (doc.data()['deleteReason'] == DeleteReason.festival && deletedFestivalIds.contains(festivalId)) {
          continue;
        }
        if (sub == 'bills') {
          await finance.purgeBill(festivalId: festivalId, billId: doc.id);
        } else {
          await finance.purgeFund(festivalId: festivalId, fundId: doc.id);
        }
      }
    }

    final count = purgedFestivalIds.length;
    if (count > 0) debugPrint('TrashMaintenance: purged $count festival(s)');
  }
}
