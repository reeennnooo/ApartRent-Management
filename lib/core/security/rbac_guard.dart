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

  static const Set<AppPermission> _financeStaffPermissions = {
    AppPermission.viewDashboard,
    AppPermission.viewInvoices,
    AppPermission.generateBulkInvoices,
    AppPermission.sendInvoice,
    AppPermission.showPaymentGateway,
    AppPermission.viewHistory,
    AppPermission.exportReceiptAndCsv,
    AppPermission.viewUnits,
  };

  static bool can(UserRole role, AppPermission permission) {
    if (role == UserRole.admin) return true;
    return _financeStaffPermissions.contains(permission);
  }

  static bool canUser(AppUser? user, AppPermission permission) {
    if (user == null) return false;
    return can(user.role, permission);
  }

  static void ensure(AppUser? user, AppPermission permission) {
    if (!canUser(user, permission)) {
      throw const UnauthorizedException(
        'Akses ditolak: fitur ini khusus untuk peran Admin.',
      );
    }
  }
}
