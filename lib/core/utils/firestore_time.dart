// lib/core/utils/firestore_time.dart

import 'package:cloud_firestore/cloud_firestore.dart';

/// Reads a stored time. Right after a write, a server timestamp is still
/// pending and reads as null; then [fallback] (or now) is shown until the
/// server value arrives (CONVENTIONS §6). Display only: never write it back.
DateTime readTime(Object? value, {DateTime? fallback}) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return fallback ?? DateTime.now();
}

/// Like [readTime], but keeps null when the field is missing.
DateTime? readTimeOrNull(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}
