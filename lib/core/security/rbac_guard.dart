import '../../features/auth/domain/app_user.dart';

enum AppPermission {
  viewDashboard,
  viewInvoices,
  generateBulkInvoices,
  sendInvoice,
  showPaymentGateway,
  reviseInvoice,
  deleteInvoice,
  viewHistory,
  exportReceiptAndCsv,
  viewUnits,
  manageUnits,
  accessSettings,
  viewAuditLog,
  resetData,
  manageAccounts,
}

class UnauthorizedException implements Exception {
  const UnauthorizedException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RbacGuard {
  RbacGuard._();

  static bool can(UserRole role, AppPermission permission) {
    return role == UserRole.admin;
  }

  static bool canUser(AppUser? user, AppPermission permission) {
    if (user == null) return false;
    return can(user.role, permission);
  }

  static void ensure(AppUser? user, AppPermission permission) {
    if (!canUser(user, permission)) {
      throw const UnauthorizedException(
        'Akses ditolak: silakan masuk sebagai Admin terlebih dahulu.',
      );
    }
  }
}
