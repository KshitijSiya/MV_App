import 'package:mv_app/features/finance/models/festival_bill_model.dart';

/// Centralized permission/RBAC logic for Finance module
/// Checks if user can perform actions based on role, ownership, and time window
class PermissionService {
  // Edit/Delete time window: 5 minutes for testing (change to 60 before APK release)
  static const int editWindowMinutes = 5;

  /// Check if user can edit a bill
  /// Rules:
  /// - Admin: Always can edit (anytime)
  /// - Member/Creator: Can edit own bill within time window
  /// - Viewer: Can NEVER edit
  /// - Others: Cannot edit
  static bool canEditBill({
    required FestivalBillModel bill,
    required String currentUserUid,
    required String currentUserRole,
  }) {
    // Admin can edit anytime
    if (currentUserRole == 'Admin') {
      return true;
    }

    // Viewer can NEVER edit (critical: prevent viewer bypass)
    if (currentUserRole == 'Viewer') {
      return false;
    }

    // Member/Creator can edit only within time window
    if (currentUserRole == 'Member' && bill.createdBy == currentUserUid) {
      final elapsed = DateTime.now().difference(bill.createdAt);
      return elapsed.inMinutes < editWindowMinutes;
    }

    // Others cannot edit
    return false;
  }

  /// Check if user can delete a bill
  /// Rules: Same as edit (soft delete)
  /// - Admin: Always can delete (anytime)
  /// - Member/Creator: Can delete own within time window
  /// - Viewer: Can NEVER delete
  /// - Others: Cannot delete
  static bool canDeleteBill({
    required FestivalBillModel bill,
    required String currentUserUid,
    required String currentUserRole,
  }) {
    // Admin can delete anytime
    if (currentUserRole == 'Admin') {
      return true;
    }

    // Viewer can NEVER delete
    if (currentUserRole == 'Viewer') {
      return false;
    }

    // Member/Creator can delete only within time window
    if (currentUserRole == 'Member' && bill.createdBy == currentUserUid) {
      final elapsed = DateTime.now().difference(bill.createdAt);
      return elapsed.inMinutes < editWindowMinutes;
    }

    // Others cannot delete
    return false;
  }

  /// Check if user can edit a fund (not currently used - funds are delete-only)
  /// Rules: Same as bill
  static bool canEditFund({
    required dynamic fund,
    required String currentUserUid,
    required String currentUserRole,
  }) {
    if (currentUserRole == 'Admin') {
      return true;
    }

    if (currentUserRole == 'Viewer') {
      return false;
    }

    if (currentUserRole == 'Member' && fund.createdBy == currentUserUid) {
      final elapsed = DateTime.now().difference(fund.createdAt);
      return elapsed.inMinutes < editWindowMinutes;
    }

    return false;
  }

  /// Check if user can delete a fund
  /// Rules: Same as bill
  static bool canDeleteFund({
    required dynamic fund,
    required String currentUserUid,
    required String currentUserRole,
  }) {
    if (currentUserRole == 'Admin') {
      return true;
    }

    if (currentUserRole == 'Viewer') {
      return false;
    }

    if (currentUserRole == 'Member' && fund.createdBy == currentUserUid) {
      final elapsed = DateTime.now().difference(fund.createdAt);
      return elapsed.inMinutes < editWindowMinutes;
    }

    return false;
  }

  /// Check if user can create categories (Admin only)
  static bool canCreateCategory({required String currentUserRole}) {
    return currentUserRole == 'Admin';
  }

  /// Check if user can mark a reimbursement as settled/paid from fund
  /// Rules:
  /// - Bill must currently have isReimbursement == true
  /// - Admin: Always can settle (anytime)
  /// - Member/Creator: Can settle their own reimbursement (confirm receipt of funds)
  /// - Viewer and other members: Cannot settle
  static bool canSettleReimbursement({
    required FestivalBillModel bill,
    required String currentUserUid,
    required String currentUserRole,
  }) {
    if (!bill.isReimbursement) return false;
    if (currentUserRole == 'Admin') return true;
    if (currentUserRole == 'Member' && bill.createdBy == currentUserUid) return true;
    return false;
  }

  /// Get remaining edit time in minutes (for UI display if needed)
  /// Returns -1 if already expired
  static int getRemainingEditMinutes(DateTime createdAt) {
    final elapsed = DateTime.now().difference(createdAt);
    final remainingMinutes = editWindowMinutes - elapsed.inMinutes;
    return remainingMinutes > 0 ? remainingMinutes : -1;
  }
}
