// lib/core/services/safe_save.dart

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/services/firestore_writer.dart';

/// Thrown when someone tries to change a locked festival (thrown from T10).
class FestivalLockedException implements Exception {
  const FestivalLockedException();
  @override
  String toString() => 'This festival is locked';
}

/// Throw this from a save action to show [message] to the user as it is
/// (for example a validation problem found while saving).
class SafeSaveException implements Exception {
  const SafeSaveException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SafeSaveMessages {
  SafeSaveMessages._();
  static const noInternet = 'No internet. Connect and try again.';
  static const noPermission = "You don't have permission to do this.";
  static const locked = 'This festival is locked.';
  static const generic = 'Something went wrong, please try again.';
  static const photoUploadFailed = 'Photo upload failed. Check your internet and try again.';
}

/// True when the Firestore SERVER answers within [AppLimits.onlineCheckTimeout].
///
/// Reads the tiny `app_config/settings` doc (readable by everyone) straight
/// from the server, never the device cache. Returns false on any error or
/// timeout. Costs one read per save (T05, CONVENTIONS §2).
Future<bool> isServerReachable() async {
  try {
    await FirebaseFirestore.instance
        .collection('app_config')
        .doc('settings')
        .get(const GetOptions(source: Source.server))
        .timeout(AppLimits.onlineCheckTimeout);
    return true;
  } catch (e) {
    debugPrint('isServerReachable: $e');
    return false;
  }
}

/// Plain-language text for any error a save can throw (CONVENTIONS §2).
String friendlySaveError(Object error) {
  if (error is SafeSaveException) return error.message;
  if (error is FestivalLockedException) return SafeSaveMessages.locked;
  if (error is TimeoutException) return SafeSaveMessages.noInternet;
  if (error is FirebaseException) {
    switch (error.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return SafeSaveMessages.noInternet;
      case 'permission-denied':
        return SafeSaveMessages.noPermission;
    }
  }
  return SafeSaveMessages.generic;
}

/// Runs one save (create, update or delete) safely:
/// - first checks the server is reachable; if not, shows "No internet" and
///   stops, so nothing is ever queued offline (D12)
/// - [action] must write through a transaction (`commitWrites` /
///   `runWriteTransaction` in the services, or [runSafeTransaction]), never a
///   plain write or batch, which Firestore would queue offline
/// - times out after [timeout] ([AppLimits.saveTimeout] by default; pass
///   [AppLimits.bulkJobTimeout] for a job split into several transactions)
/// - never throws to the caller: returns true on success, false on failure
/// - shows a SnackBar with a plain message on failure, and [successMessage] on success
///
/// Callers reset their own loading flags in `finally` and close dialogs only
/// when this returns true.
Future<bool> runSafeSave(
  BuildContext context,
  Future<void> Function() action, {
  String? successMessage,
  Duration? timeout,
}) async {
  // Read everything from context before the first await.
  final messenger = ScaffoldMessenger.maybeOf(context);
  final errorColor = Theme.of(context).colorScheme.error;

  try {
    if (!await isServerReachable()) {
      throw const SafeSaveException(SafeSaveMessages.noInternet);
    }
    await action().timeout(timeout ?? AppLimits.saveTimeout);
    if (successMessage != null) {
      messenger?.showSnackBar(SnackBar(content: Text(successMessage)));
    }
    return true;
  } catch (e, st) {
    debugPrint('runSafeSave failed: $e\n$st');
    messenger?.showSnackBar(
      SnackBar(
        content: Text(friendlySaveError(e)),
        backgroundColor: errorColor,
      ),
    );
    return false;
  }
}

/// [runSafeSave] for a save written directly as one Firestore transaction.
/// Reads go through `tx.get` before any write. Prefer a service method that
/// uses `runWriteTransaction`; this is for the rare save with no service.
Future<bool> runSafeTransaction(
  BuildContext context,
  Future<void> Function(Transaction tx) action, {
  String? successMessage,
}) =>
    runSafeSave(
      context,
      () => runWriteTransaction<void>(FirebaseFirestore.instance, (tx, _) => action(tx)),
      successMessage: successMessage,
    );

/// Uploads a photo as its own step, before the Firestore save (CONVENTIONS §1).
/// Returns the result, or null on failure (a plain message is shown).
///
/// Order for a save with a photo (T05): check online, then upload, then the
/// transaction. So this first checks the server is reachable and stops with
/// "No internet" before spending data on an upload that couldn't be saved.
///
/// Kept apart from [runSafeSave] so a slow upload can never make the save
/// time out while the save itself still goes through in the background.
Future<T?> runSafeUpload<T>(BuildContext context, Future<T> Function() upload) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final errorColor = Theme.of(context).colorScheme.error;
  if (!await isServerReachable()) {
    messenger?.showSnackBar(
      SnackBar(content: const Text(SafeSaveMessages.noInternet), backgroundColor: errorColor),
    );
    return null;
  }
  try {
    return await upload().timeout(AppLimits.uploadTimeout);
  } catch (e, st) {
    debugPrint('runSafeUpload failed: $e\n$st');
    final message = e is SafeSaveException
        ? e.message
        : SafeSaveMessages.photoUploadFailed;
    messenger?.showSnackBar(SnackBar(content: Text(message), backgroundColor: errorColor));
    return null;
  }
}
