import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/user_repository_impl.dart';
import '../../features/auth/domain/user_repository.dart';
import '../../features/invoices/data/invoice_repository_impl.dart';
import '../../features/invoices/domain/invoice_repository.dart';
import '../../features/settings/data/audit_log_repository_impl.dart';
import '../../features/settings/data/settings_repository_impl.dart';
import '../../features/settings/domain/audit_log_repository.dart';
import '../../features/settings/domain/settings_repository.dart';
import '../../features/units/data/unit_repository_impl.dart';
import '../../features/units/domain/unit_repository.dart';
import '../database/app_database.dart';
import '../network/api_client.dart';
import '../services/app_update_service.dart';
import '../services/auto_wa_reminder_service.dart';
import '../services/csv_export_service.dart';
import '../services/midtrans_service.dart';
import '../services/midtrans_webhook_handler.dart';
import '../services/notification_service.dart';
import '../services/pdf_receipt_service.dart';

/// Core database provider. Override in tests with an in-memory FFI database.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Centralized HTTP client ready for Midtrans & future REST API + PostgreSQL.
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

/// Repository providers — swap these overrides to connect a remote REST API + PostgreSQL backend.
final userRepositoryProvider = Provider<UserRepository>(
  (ref) => SqliteUserRepository(ref.watch(appDatabaseProvider)),
);

final unitRepositoryProvider = Provider<UnitRepository>(
  (ref) => SqliteUnitRepository(ref.watch(appDatabaseProvider)),
);

final invoiceRepositoryProvider = Provider<InvoiceRepository>(
  (ref) => SqliteInvoiceRepository(ref.watch(appDatabaseProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SqliteSettingsRepository(ref.watch(appDatabaseProvider)),
);

final auditLogRepositoryProvider = Provider<AuditLogRepository>(
  (ref) => SqliteAuditLogRepository(ref.watch(appDatabaseProvider)),
);

/// Modular service providers.
final midtransServiceProvider = Provider<MidtransService>(
  (ref) => MidtransService(ref.watch(apiClientProvider)),
);

final midtransWebhookHandlerProvider = Provider<MidtransWebhookHandler>(
  (ref) => const MidtransWebhookHandler(),
);

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(ref.watch(apiClientProvider)),
);

final pdfReceiptServiceProvider = Provider<PdfReceiptService>(
  (ref) => const PdfReceiptService(),
);

final csvExportServiceProvider = Provider<CsvExportService>(
  (ref) => const CsvExportService(),
);

final appUpdateServiceProvider = Provider<AppUpdateService>(
  (ref) => AppUpdateService(ref.watch(apiClientProvider)),
);

final autoWaReminderServiceProvider = Provider<AutoWaReminderService>(
  (ref) => AutoWaReminderService(
    appDatabase: ref.watch(appDatabaseProvider),
    notificationService: ref.watch(notificationServiceProvider),
    auditLogRepository: ref.watch(auditLogRepositoryProvider),
  ),
);

/// Global data revision trigger to synchronize Dashboard, Invoices, History,
/// Units, and Audit Log automatically after any mutation.
final dataRefreshTriggerProvider = StateProvider<int>((ref) => 0);

void notifyDataChanged(Ref ref) {
  ref.read(dataRefreshTriggerProvider.notifier).state++;
}
