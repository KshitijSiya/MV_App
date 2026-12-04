// lib/core/constants/app_limits.dart

/// Every limit and fixed number the app uses, in one place (CONVENTIONS §8).
/// Screens and services read these instead of hard-coding values.
class AppLimits {
  AppLimits._();

  // ---------- Photos (CONVENTIONS §1, D14) ----------
  /// Largest photo allowed after compression, checked right after picking.
  static const int maxImageBytes = 2 * 1024 * 1024;
  static const String imageTooLargeMessage =
      'Photo is too large (over 2 MB). Please pick a smaller one.';

  static const double receiptImageMaxSize = 1280; // px, width and height
  static const int receiptImageQuality = 80;

  static const double memoryImageMaxSize = 1920; // px, width and height
  static const int memoryImageQuality = 88;

  /// Viewed photos stay on the device this long, at most this many (D13, T05).
  static const Duration photoCacheStalePeriod = Duration(days: 30);
  static const int photoCacheMaxFiles = 200;

  // ---------- Permissions (D5, D6) ----------
  /// Members can edit/delete their own receipts and collections for this long.
  static const int editWindowMinutes = 5;

  /// Members can edit/delete their own hub items (to-dos, notes, vendors, memories) for this long.
  static const Duration hubCreatorWindow = Duration(hours: 1);

  /// Most memories (photos) per festival.
  static const int maxMemories = 2;

  // ---------- Text lengths ----------
  /// Names and titles: festival, receipt, collection source, paid by, to-do group, note title, vendor.
  static const int maxNameLength = 30;
  static const int maxDescriptionLength = 150; // receipt description
  static const int maxNoteLength = 300; // note content
  static const int maxCaptionLength = 60; // memory caption
  static const int maxContactNameLength = 40; // member directory name
  static const int maxUnlockReasonLength = 100; // festival unlock reason (T10)
  static const int phoneDigits = 10;

  // ---------- Money ----------
  /// Amounts are whole rupees, at most 7 digits (₹99,99,999).
  static const int maxAmountDigits = 7;

  // ---------- Trash and locking (T09, T10) ----------
  /// Deleted festivals, receipts and collections stay in Trash this long,
  /// then the Admin's app purges them (D24).
  static const int trashRetentionDays = 30;
  /// A festival with no activity for longer than this is locked (D26, T10).
  static const int autoLockInactivityDays = 30;

  // ---------- Network (CONVENTIONS §2) ----------
  static const Duration saveTimeout = Duration(seconds: 15);
  static const Duration onlineCheckTimeout = Duration(seconds: 5);

  /// Photo uploads to Cloudinary run as their own step, before the save,
  /// with a longer limit (a 2 MB photo on a weak signal can take a while).
  static const Duration uploadTimeout = Duration(minutes: 2);

  /// Big jobs split into several transactions (deleting, restoring or purging
  /// a whole festival, T09). Each transaction still has [saveTimeout].
  static const Duration bulkJobTimeout = Duration(minutes: 5);

  // ---------- Firestore ----------
  /// Most writes in one transaction or batch (Firestore allows 500;
  /// CONVENTIONS §5). Bigger jobs are split into chunks.
  static const int maxWritesPerCommit = 450;

  // ---------- Dates ----------
  /// First year in the year picker and the earliest pickable date.
  static const int firstYear = 2025;
}
