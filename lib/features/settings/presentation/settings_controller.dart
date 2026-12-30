import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/rbac_guard.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/app_settings.dart';
import '../domain/audit_log.dart';

final appSettingsProvider = FutureProvider<AppSettings>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  return ref.watch(settingsRepositoryProvider).getSettings();
});

final auditLogSearchProvider = StateProvider<String>((ref) => '');

final auditLogsProvider = FutureProvider<List<AuditLog>>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  final query = ref.watch(auditLogSearchProvider);
  return ref
      .watch(auditLogRepositoryProvider)
      .getLogs(searchQuery: query, limit: 200);
});

final managedAccountsProvider = FutureProvider<List<AppUser>>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  return ref.watch(userRepositoryProvider).getAllUsers();
});

class SettingsActionController {
  SettingsActionController(this._ref);

  final Ref _ref;

  Future<void> saveSettings(AppSettings updated) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.accessSettings);

    await _ref.read(settingsRepositoryProvider).saveSettings(updated);
    if (updated.apiBaseUrl.trim().isNotEmpty) {
      _ref
          .read(apiClientProvider)
          .configure(baseUrl: updated.apiBaseUrl.trim());
    }
    await _ref
        .read(autoWaReminderServiceProvider)
        .syncNativeBackgroundScheduler(updated);

    final autoWaStatus = updated.autoWaEnabled
        ? 'Aktif (H-${updated.autoWaDaysBefore}, ${updated.waGatewayProvider.label})'
        : 'Nonaktif';

    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'UPDATE_SETTINGS',
          entityType: 'settings',
          entityId: '1',
          details:
              'Memperbarui pengaturan: Mode Midtrans ${updated.midtransModeLabel}, Denda default Rp ${updated.defaultLateFee}, Jatuh tempo tgl ${updated.defaultDueDay}, Tagih WA Otomatis $autoWaStatus (${updated.effectiveCompanyName}).',
        );
    notifyDataChanged(_ref);
  }

  Future<void> updateAccount({
    required AppUser target,
    required String name,
    required String email,
    required String pin,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.manageAccounts);

    final normalizedEmail = email.trim().toLowerCase();
    final allUsers = await _ref.read(userRepositoryProvider).getAllUsers();
    final emailTaken = allUsers.any(
      (u) => u.email.toLowerCase() == normalizedEmail && u.id != target.id,
    );
    if (emailTaken) {
      throw Exception('Email "$normalizedEmail" sudah digunakan akun lain.');
    }

    final updated = target.copyWith(
      name: name.trim(),
      email: normalizedEmail,
      pin: pin.trim(),
      updatedAt: DateTime.now(),
    );

    await _ref.read(userRepositoryProvider).updateUser(updated);
    await _ref.read(authControllerProvider.notifier).loadAccounts();
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'UPDATE_ACCOUNT',
          entityType: 'user',
          entityId: target.id,
          details:
              'Memperbarui akun ${target.role.label}: ${updated.name} (${updated.email}).',
        );
    notifyDataChanged(_ref);
  }

  Future<void> clearAllOperationalData() async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.resetData);

    await _ref.read(settingsRepositoryProvider).clearAllOperationalData();
    notifyDataChanged(_ref);
  }
}

final settingsActionControllerProvider = Provider<SettingsActionController>(
  (ref) => SettingsActionController(ref),
);
