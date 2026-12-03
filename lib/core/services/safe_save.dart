// lib/core/services/safe_save.dart

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mv_app/core/constants/app_limits.dart';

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
/// - times out after [AppLimits.saveTimeout]
/// - never throws to the caller: returns true on success, false on failure
/// - shows a SnackBar with a plain message on failure, and [successMessage] on success
///
/// Callers reset their own loading flags in `finally` and close dialogs only
/// when this returns true.
Future<bool> runSafeSave(
  BuildContext context,
  Future<void> Function() action, {
  String? successMessage,
}) async {
  // Read everything from context before the first await.
  final messenger = ScaffoldMessenger.maybeOf(context);
  final errorColor = Theme.of(context).colorScheme.error;

  // ---- T05: online check + transaction go here ----
  // Before running [action], T05 adds a server-only read with
  // AppLimits.onlineCheckTimeout and stops with SafeSaveMessages.noInternet
  // if it fails, so nothing is ever queued offline.
  // ---- end T05 ----

  try {
    await action().timeout(AppLimits.saveTimeout);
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

/// Uploads a photo as its own step, before the Firestore save (CONVENTIONS §1).
/// Returns the result, or null on failure (a plain message is shown).
///
/// Kept apart from [runSafeSave] so a slow upload can never make the save
/// time out while the save itself still goes through in the background.
Future<T?> runSafeUpload<T>(BuildContext context, Future<T> Function() upload) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final errorColor = Theme.of(context).colorScheme.error;
  try {
    return await upload().timeout(AppLimits.uploadTimeout);
  } catch (e, st) {
    debugPrint('runSafeUpload failed: $e\n$st');
    final message = e is SafeSaveException
        ? e.message
        : 'Could not upload the photo. Check your internet and try again.';
    messenger?.showSnackBar(SnackBar(content: Text(message), backgroundColor: errorColor));
    return null;
  }
}
