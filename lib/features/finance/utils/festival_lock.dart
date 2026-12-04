// lib/features/finance/utils/festival_lock.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/firestore_writer.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/utils/firestore_time.dart';

/// The one rule for "is this festival locked?" (T10, D25-D28).
///
/// Locked when the Admin locked it ([isLocked]), or when nothing happened in
/// it for [AppLimits.autoLockInactivityDays] (D26). The inactivity clock runs
/// from the later of [lastActivityAt] and [unlockedAt], so an unlock restarts
/// it. Festivals from before T04 have no [lastActivityAt]: [createdAt] is
/// used until the backfill sets it.
///
/// Auto-lock is computed, never stored: no write happens when it starts.
bool isFestivalLocked({
  required bool isLocked,
  required DateTime createdAt,
  DateTime? lastActivityAt,
  DateTime? unlockedAt,
  DateTime? now,
}) {
  if (isLocked) return true;
  var clockStart = lastActivityAt ?? createdAt;
  if (unlockedAt != null && unlockedAt.isAfter(clockStart)) clockStart = unlockedAt;
  final idle = (now ?? DateTime.now()).difference(clockStart);
  return idle > const Duration(days: AppLimits.autoLockInactivityDays);
}

/// [isFestivalLocked] for raw festival data, as read inside a transaction.
bool isFestivalDataLocked(Map<String, dynamic> data, {DateTime? now}) => isFestivalLocked(
      isLocked: data['isLocked'] == true,
      // A festival with no times at all is treated as active, never locked by mistake.
      createdAt: readTime(data['createdAt']),
      lastActivityAt: readTimeOrNull(data['lastActivityAt']),
      unlockedAt: readTimeOrNull(data['unlockedAt']),
      now: now,
    );

/// Throws when [festival] can't take writes: gone, in Trash, or locked
/// ([FestivalLockedException] → "This festival is locked.").
void ensureFestivalWritable(DocumentSnapshot<Map<String, dynamic>> festival) {
  final data = festival.data();
  if (!festival.exists || data == null) {
    throw const SafeSaveException('This festival no longer exists.');
  }
  if (data['isDeleted'] == true) {
    throw const SafeSaveException('This festival is in Trash.');
  }
  if (isFestivalDataLocked(data)) throw const FestivalLockedException();
}

/// Runs a write INSIDE a festival (receipts, collections, notes, to-dos,
/// memories) as one transaction (T10, CONVENTIONS §2):
/// 1. reads the festival doc and stops if it is locked, so a screen that was
///    already open can't write after someone else locked it
/// 2. runs [action]; its own reads (`tx.get`) must come before its writes
/// 3. sets `festivals/{id}.lastActivityAt` (D26)
Future<T> runFestivalWrite<T>(
  FirebaseFirestore firestore,
  String festivalId,
  Future<T> Function(Transaction tx, FirestoreWriter w) action,
) =>
    runWriteTransaction<T>(firestore, (tx, w) async {
      ensureFestivalWritable(await tx.get(firestore.collection('festivals').doc(festivalId)));
      final result = await action(tx, w);
      queueFestivalActivity(w, firestore, festivalId);
      return result;
    });
