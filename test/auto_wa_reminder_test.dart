import 'dart:io';

import 'package:apartrent_management/app.dart';
import 'package:apartrent_management/core/database/app_database.dart';
import 'package:apartrent_management/core/network/api_client.dart';
import 'package:apartrent_management/core/providers/core_providers.dart';
import 'package:apartrent_management/core/services/auto_wa_reminder_service.dart';
import 'package:apartrent_management/core/services/notification_service.dart';
import 'package:apartrent_management/features/auth/domain/app_user.dart';
import 'package:apartrent_management/features/invoices/domain/invoice.dart';
import 'package:apartrent_management/features/invoices/presentation/auto_wa_reminder_controller.dart';
import 'package:apartrent_management/features/settings/data/audit_log_repository_impl.dart';
import 'package:apartrent_management/features/settings/data/settings_repository_impl.dart';
import 'package:apartrent_management/features/settings/domain/app_settings.dart';
import 'package:apartrent_management/features/units/data/unit_repository_impl.dart';
import 'package:apartrent_management/features/units/domain/apartment_unit.dart';
import 'package:apartrent_management/features/update/presentation/update_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _RecordedPost {
  const _RecordedPost({
    required this.url,
    required this.body,
    required this.headers,
  });

  final String url;
  final Map<String, dynamic> body;
  final Map<String, dynamic>? headers;
}

class _RecordingApiClient extends ApiClient {
  final List<_RecordedPost> posts = [];

  @override
  Future<Map<String, dynamic>> postJson(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? headers,
  }) async {
    posts.add(
      _RecordedPost(
        url: urlOrPath,
        body: Map<String, dynamic>.from(body ?? const {}),
        headers: headers != null ? Map<String, dynamic>.from(headers) : null,
      ),
    );
    return {'status': true, 'detail': 'sent'};
  }
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('PT Sahabat Sakinah Amanah WA Message Template', () {
    test('starts with greeting from PT Sahabat Sakinah Amanah, details rent data, and closes with terima kasih', () {
      final service = NotificationService(ApiClient());
      final now = DateTime(2026, 12, 8);
      final invoice = Invoice(
        id: 'inv-h2',
        invoiceNumber: 'INV/202612/A1205-0001',
        unitId: 'u-1',
        unitNumber: 'A-1205',
        tower: 'Tower A',
        floor: 12,
        tenantName: 'Ahmad Fauzi',
        tenantPhone: '081234567890',
        tenantEmail: 'ahmad@example.com',
        period: '2026-12',
        baseRent: 4500000,
        lateFee: 0,
        totalAmount: 4500000,
        dueDate: DateTime(2026, 12, 10),
        status: InvoiceStatus.pending,
        vaBank: 'BCA',
        vaNumber: '39010012345678',
        createdAt: now,
        updatedAt: now,
      );

      final msg = service.buildInvoiceMessage(invoice, daysUntilDue: 2);

      expect(msg.startsWith("Assalamu'alaikum"), isTrue);
      expect(msg, contains('Salam hangat dari *PT Sahabat Sakinah Amanah*.'));
      expect(msg, contains('2 hari lagi'));
      expect(msg, contains('INV/202612/A1205-0001'));
      expect(msg, contains('A-1205 (Tower A, Lantai 12)'));
      expect(msg, contains('Ahmad Fauzi'));
      expect(msg, contains('Rp 4.500.000'));
      expect(msg, contains('10 Desember 2026'));
      expect(msg, contains('39010012345678'));
      expect(msg, contains('kami ucapkan terima kasih.'));
      expect(msg.endsWith('*PT Sahabat Sakinah Amanah*'), isTrue);
    });

    test(
      'builds polite unit reminder message when invoice is not generated yet',
      () {
        final service = NotificationService(ApiClient());
        final now = DateTime(2026, 12, 8);
        final unit = ApartmentUnit(
          id: 'u-2',
          unitNumber: 'B-0803',
          tower: 'Tower B',
          floor: 8,
          unitType: '2BR',
          tenantName: 'Siti Aminah',
          tenantPhone: '081298765432',
          tenantEmail: 'siti@example.com',
          monthlyRent: 6000000,
          status: UnitStatus.occupied,
          paymentDueDate: DateTime(2026, 12, 10),
          createdAt: now,
          updatedAt: now,
        );

        final msg = service.buildUnitReminderMessage(
          unit,
          dueDate: DateTime(2026, 12, 10),
          daysUntilDue: 2,
        );

        expect(msg.startsWith("Assalamu'alaikum"), isTrue);
        expect(msg, contains('Salam hangat dari *PT Sahabat Sakinah Amanah*.'));
        expect(msg, contains('2 hari lagi'));
        expect(msg, contains('B-0803 (Tower B, Lantai 8, Tipe 2BR)'));
        expect(msg, contains('Siti Aminah'));
        expect(msg, contains('Rp 6.000.000'));
        expect(msg, contains('10 Desember 2026'));
        expect(msg, contains('terima kasih'));
        expect(msg.endsWith('*PT Sahabat Sakinah Amanah*'), isTrue);
      },
    );
  });

  group('AutoWaReminderService H-2 detection & Fonnte auto-dispatch', () {
    late AppDatabase db;
    late SqliteUnitRepository unitRepo;
    late SqliteAuditLogRepository auditRepo;
    late _RecordingApiClient recordingApi;
    late AutoWaReminderService reminderService;

    setUp(() async {
      db = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      await db.database;
      unitRepo = SqliteUnitRepository(db);
      auditRepo = SqliteAuditLogRepository(db);
      recordingApi = _RecordingApiClient();
      reminderService = AutoWaReminderService(
        appDatabase: db,
        notificationService: NotificationService(recordingApi),
        auditLogRepository: auditRepo,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('detects unpaid H-2 invoices and occupied H-2 units while skipping H-3, paid, and empty phone', () async {
      final refToday = DateTime(2026, 12, 8, 9, 0);
      final dueH2 = DateTime(2026, 12, 10);
      final dueH3 = DateTime(2026, 12, 11);
      final sqlite = await db.database;

      // Unit A: has unpaid invoice due in 2 days -> INCLUDE
      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-a',
          unitNumber: 'A-101',
          tower: 'Tower A',
          floor: 1,
          unitType: '1BR',
          tenantName: 'Penyewa A',
          tenantPhone: '081111111111',
          tenantEmail: 'a@example.com',
          monthlyRent: 4000000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH2,
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );
      await sqlite.insert(
        'invoices',
        Invoice(
          id: 'inv-a',
          invoiceNumber: 'INV/202612/A101-0001',
          unitId: 'u-a',
          unitNumber: 'A-101',
          tower: 'Tower A',
          floor: 1,
          tenantName: 'Penyewa A',
          tenantPhone: '081111111111',
          tenantEmail: 'a@example.com',
          period: '2026-12',
          baseRent: 4000000,
          lateFee: 0,
          totalAmount: 4000000,
          dueDate: dueH2,
          status: InvoiceStatus.pending,
          createdAt: refToday,
          updatedAt: refToday,
        ).toMap(),
      );

      // Unit B: occupied unit without invoice yet, due in 2 days -> INCLUDE
      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-b',
          unitNumber: 'B-202',
          tower: 'Tower B',
          floor: 2,
          unitType: 'Studio',
          tenantName: 'Penyewa B',
          tenantPhone: '082222222222',
          tenantEmail: 'b@example.com',
          monthlyRent: 3500000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH2,
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );

      // Unit C: due in 3 days (H-3) -> SKIP
      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-c',
          unitNumber: 'C-303',
          tower: 'Tower C',
          floor: 3,
          unitType: '1BR',
          tenantName: 'Penyewa C',
          tenantPhone: '083333333333',
          tenantEmail: 'c@example.com',
          monthlyRent: 4000000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH3,
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );

      // Unit D: due in 2 days, already paid in Dec 2026 -> SKIP
      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-d',
          unitNumber: 'D-404',
          tower: 'Tower D',
          floor: 4,
          unitType: '1BR',
          tenantName: 'Penyewa D',
          tenantPhone: '084444444444',
          tenantEmail: 'd@example.com',
          monthlyRent: 4000000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH2,
          lastPaymentDate: DateTime(2026, 12, 5),
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );

      // Unit E: due in 2 days, PAID invoice -> SKIP
      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-e',
          unitNumber: 'E-505',
          tower: 'Tower E',
          floor: 5,
          unitType: '1BR',
          tenantName: 'Penyewa E',
          tenantPhone: '085555555555',
          tenantEmail: 'e@example.com',
          monthlyRent: 4000000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH2,
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );
      await sqlite.insert(
        'invoices',
        Invoice(
          id: 'inv-e',
          invoiceNumber: 'INV/202612/E505-0001',
          unitId: 'u-e',
          unitNumber: 'E-505',
          tower: 'Tower E',
          floor: 5,
          tenantName: 'Penyewa E',
          tenantPhone: '085555555555',
          tenantEmail: 'e@example.com',
          period: '2026-12',
          baseRent: 4000000,
          lateFee: 0,
          totalAmount: 4000000,
          dueDate: dueH2,
          status: InvoiceStatus.paid,
          paidAt: DateTime(2026, 12, 6),
          createdAt: refToday,
          updatedAt: refToday,
        ).toMap(),
      );

      // Unit F: due in 2 days, empty phone -> SKIP
      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-f',
          unitNumber: 'F-606',
          tower: 'Tower F',
          floor: 6,
          unitType: 'Studio',
          tenantName: 'Penyewa F',
          tenantPhone: '',
          tenantEmail: 'f@example.com',
          monthlyRent: 3000000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH2,
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );

      final settings = AppSettings.defaults();
      final targets = await reminderService.findDueTargets(
        settings: settings,
        referenceNow: refToday,
      );

      expect(targets.map((t) => t.unitNumber).toList(), ['A-101', 'B-202']);
      expect(targets.first.isFromInvoice, isTrue);
      expect(targets.last.isFromInvoice, isFalse);

      // Mark first target reminded and confirm duplicate suppression
      await reminderService.markTargetReminded(
        targets.first,
        channel: 'WhatsApp',
        sentAt: refToday,
      );

      final pendingAfter = await reminderService.findDueTargets(
        settings: settings,
        referenceNow: refToday,
        includeAlreadyReminded: false,
      );
      expect(pendingAfter.map((t) => t.unitNumber).toList(), ['B-202']);

      final allAfter = await reminderService.findDueTargets(
        settings: settings,
        referenceNow: refToday,
        includeAlreadyReminded: true,
      );
      expect(allAfter.length, 2);
      expect(
        allAfter.firstWhere((t) => t.unitNumber == 'A-101').alreadyReminded,
        isTrue,
      );
    });

    test('dispatches automatically via Fonnte API, logs audit trail, and prevents duplicate sends', () async {
      final refToday = DateTime(2026, 12, 8, 9, 0);
      final dueH2 = DateTime(2026, 12, 10);

      await unitRepo.upsertUnit(
        ApartmentUnit(
          id: 'u-auto-1',
          unitNumber: 'A-1205',
          tower: 'Tower A',
          floor: 12,
          unitType: '1BR',
          tenantName: 'Budi Santoso',
          tenantPhone: '081234567890',
          tenantEmail: 'budi@example.com',
          monthlyRent: 4500000,
          status: UnitStatus.occupied,
          paymentDueDate: dueH2,
          createdAt: refToday,
          updatedAt: refToday,
        ),
      );

      final fonnteSettings = AppSettings.defaults().copyWith(
        autoWaEnabled: true,
        autoWaDaysBefore: 2,
        waGatewayProvider: WaGatewayProvider.fonnte,
        waGatewayToken: 'TEST-FONNTE-TOKEN',
      );
      final admin = AppUser(
        id: 'usr_admin_1',
        name: 'Admin Utama',
        email: 'admin@apartrent.id',
        role: UserRole.admin,
        pin: '123456',
        updatedAt: refToday,
      );

      final firstRun = await reminderService.runAutomaticCheckAndDispatch(
        settings: fonnteSettings,
        actor: admin,
        referenceNow: refToday,
        notifyAndroidSystem: false,
      );

      expect(firstRun.usedAutomatedGateway, isTrue);
      expect(firstRun.autoSentCount, 1);
      expect(firstRun.failedCount, 0);
      expect(recordingApi.posts.length, 1);
      expect(recordingApi.posts.first.url, 'https://api.fonnte.com/send');
      expect(
        recordingApi.posts.first.headers?['Authorization'],
        'TEST-FONNTE-TOKEN',
      );
      expect(recordingApi.posts.first.body['target'], '6281234567890');
      expect(
        recordingApi.posts.first.body['message'],
        contains('PT Sahabat Sakinah Amanah'),
      );
      expect(
        recordingApi.posts.first.body['message'],
        contains('terima kasih'),
      );

      // Audit log recorded
      final logs = await auditRepo.getLogs();
      expect(logs.any((l) => l.action == 'AUTO_WA_H2_SENT'), isTrue);

      // Second run on same day must send 0 duplicates
      final secondRun = await reminderService.runAutomaticCheckAndDispatch(
        settings: fonnteSettings,
        actor: admin,
        referenceNow: refToday,
        notifyAndroidSystem: false,
      );
      expect(secondRun.autoSentCount, 0);
      expect(recordingApi.posts.length, 1);
    });
  });

  group('SQLite v2 -> v3 non-destructive migration', () {
    test('preserves existing data and adds Auto WA H-2 columns with PT Sahabat Sakinah Amanah default', () async {
      final shmDir = Directory('/dev/shm');
      final baseTempDir = Platform.isLinux && await shmDir.exists()
          ? shmDir
          : Directory.systemTemp;
      final tmpDir = await baseTempDir.createTemp('apartrent_v2_mig_');
      final dbPath = '${tmpDir.path}/test_apartrent.db';
      addTearDown(() async {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      });

      // Build a legacy v2 database manually
      final legacyDb = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE users (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                email TEXT NOT NULL UNIQUE,
                role TEXT NOT NULL,
                pin TEXT NOT NULL DEFAULT '123456',
                updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE app_settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                midtrans_server_key TEXT NOT NULL DEFAULT '',
                midtrans_client_key TEXT NOT NULL DEFAULT '',
                midtrans_webhook_url TEXT NOT NULL DEFAULT '',
                midtrans_is_production INTEGER NOT NULL DEFAULT 0,
                default_late_fee INTEGER NOT NULL DEFAULT 50000,
                default_due_day INTEGER NOT NULL DEFAULT 10,
                api_base_url TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE units (
                id TEXT PRIMARY KEY,
                unit_number TEXT NOT NULL UNIQUE,
                tower TEXT NOT NULL,
                floor INTEGER NOT NULL,
                unit_type TEXT NOT NULL,
                tenant_name TEXT NOT NULL DEFAULT '',
                tenant_phone TEXT NOT NULL DEFAULT '',
                tenant_email TEXT NOT NULL DEFAULT '',
                monthly_rent INTEGER NOT NULL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'vacant',
                payment_due_date TEXT,
                last_payment_date TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE invoices (
                id TEXT PRIMARY KEY,
                invoice_number TEXT NOT NULL UNIQUE,
                unit_id TEXT NOT NULL,
                unit_number_snapshot TEXT NOT NULL,
                tower_snapshot TEXT NOT NULL,
                floor_snapshot INTEGER NOT NULL,
                tenant_name_snapshot TEXT NOT NULL,
                tenant_phone_snapshot TEXT NOT NULL,
                tenant_email_snapshot TEXT NOT NULL,
                period TEXT NOT NULL,
                base_rent INTEGER NOT NULL,
                late_fee INTEGER NOT NULL DEFAULT 0,
                total_amount INTEGER NOT NULL,
                due_date TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'pending',
                payment_channel TEXT,
                midtrans_order_id TEXT,
                midtrans_transaction_id TEXT,
                qris_payload TEXT,
                qris_expires_at TEXT,
                va_bank TEXT,
                va_number TEXT,
                receipt_number TEXT,
                paid_at TEXT,
                last_sent_at TEXT,
                last_sent_channel TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE audit_logs (
                id TEXT PRIMARY KEY,
                actor_id TEXT NOT NULL,
                actor_name TEXT NOT NULL,
                actor_role TEXT NOT NULL,
                action TEXT NOT NULL,
                entity_type TEXT NOT NULL,
                entity_id TEXT NOT NULL,
                details TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
            final nowIso = DateTime(2026, 12, 1).toIso8601String();
            await db.insert('users', {
              'id': 'usr_admin_1',
              'name': 'Admin Utama',
              'email': 'admin@apartrent.id',
              'role': 'admin',
              'pin': '123456',
              'updated_at': nowIso,
            });
            await db.insert('app_settings', {
              'id': 1,
              'midtrans_server_key': 'SB-Mid-server-preserved',
              'midtrans_client_key': 'SB-Mid-client-preserved',
              'midtrans_webhook_url': 'https://example.com/hook',
              'midtrans_is_production': 0,
              'default_late_fee': 75000,
              'default_due_day': 10,
              'api_base_url': '',
              'updated_at': nowIso,
            });
            await db.insert('units', {
              'id': 'u-legacy',
              'unit_number': 'A-999',
              'tower': 'Tower A',
              'floor': 9,
              'unit_type': '1BR',
              'tenant_name': 'Penghuni Lama',
              'tenant_phone': '081234567890',
              'tenant_email': 'lama@example.com',
              'monthly_rent': 5000000,
              'status': 'occupied',
              'payment_due_date': '2026-12-10T00:00:00.000',
              'created_at': nowIso,
              'updated_at': nowIso,
            });
          },
        ),
      );
      await legacyDb.close();

      // Re-open with AppDatabase (v3) -> triggers onUpgrade
      final upgraded = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: dbPath,
      );
      addTearDown(upgraded.close);

      final settingsRepo = SqliteSettingsRepository(upgraded);
      final settings = await settingsRepo.getSettings();
      expect(settings.midtransServerKey, 'SB-Mid-server-preserved');
      expect(settings.defaultLateFee, 75000);
      expect(settings.autoWaEnabled, isTrue);
      expect(settings.autoWaDaysBefore, 2);
      expect(settings.autoWaSendHour, 9);
      expect(settings.effectiveCompanyName, 'PT Sahabat Sakinah Amanah');
      expect(settings.waGatewayProvider, WaGatewayProvider.waLink);

      final unitRepo = SqliteUnitRepository(upgraded);
      final units = await unitRepo.getUnits();
      expect(units.length, 1);
      expect(units.first.unitNumber, 'A-999');
    });
  });

  testWidgets(
    'shows WaH2NotificationBanner when unit is due in 2 days and opens queue sheet with PT Sahabat Sakinah Amanah template',
    (tester) async {
      final inMemoryDb = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      await tester.runAsync(() => inMemoryDb.database);
      addTearDown(() async {
        await tester.runAsync(inMemoryDb.close);
      });

      final now = DateTime.now();
      final dueInTwoDays = DateTime(
        now.year,
        now.month,
        now.day,
      ).add(const Duration(days: 2));

      final unitRepo = SqliteUnitRepository(inMemoryDb);
      await tester.runAsync(
        () => unitRepo.upsertUnit(
          ApartmentUnit(
            id: 'u-h2-banner',
            unitNumber: 'A-1502',
            tower: 'Tower A',
            floor: 15,
            unitType: '1BR',
            tenantName: 'Hendra Wijaya',
            tenantPhone: '081234567890',
            tenantEmail: 'hendra@example.com',
            monthlyRent: 4800000,
            status: UnitStatus.occupied,
            paymentDueDate: dueInTwoDays,
            createdAt: now,
            updatedAt: now,
          ),
        ),
      );

      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(inMemoryDb),
            autoCheckUpdatesProvider.overrideWithValue(false),
            autoRunWaCheckOnStartupProvider.overrideWithValue(false),
          ],
          child: const ApartRentApp(),
        ),
      );
      await settle();

      // Login as Admin Utama
      await tester.ensureVisible(find.text('Admin Utama'));
      await tester.tap(find.text('Admin Utama'));
      await settle();

      // H-2 WA notification banner must appear
      expect(
        find.text('Tagih WA H-2: 1 penyewa jatuh tempo 2 hari lagi'),
        findsOneWidget,
      );
      expect(
        find.text('PT Sahabat Sakinah Amanah • Ketuk untuk kirim WA otomatis'),
        findsOneWidget,
      );

      // Tap banner button to open H-2 Queue Sheet
      await tester.tap(find.text('Kirim WA'));
      await settle();

      expect(find.text('Tagih Otomatis WA (H-2)'), findsOneWidget);
      expect(find.text('Hendra Wijaya'), findsOneWidget);
      expect(find.text('A-1502'), findsOneWidget);

      // Expand message preview and confirm PT Sahabat Sakinah Amanah + terima kasih
      await tester.tap(find.text('Lihat Pesan'));
      await settle();

      expect(
        find.textContaining('Salam hangat dari *PT Sahabat Sakinah Amanah*.'),
        findsOneWidget,
      );
      expect(find.textContaining('kami ucapkan terima kasih.'), findsOneWidget);
    },
  );
}
