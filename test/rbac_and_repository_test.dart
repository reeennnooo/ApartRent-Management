import 'dart:io';

import 'package:apartrent_management/core/database/app_database.dart';
import 'package:apartrent_management/core/security/rbac_guard.dart';
import 'package:apartrent_management/features/auth/data/user_repository_impl.dart';
import 'package:apartrent_management/features/auth/domain/app_user.dart';
import 'package:apartrent_management/features/invoices/data/invoice_repository_impl.dart';
import 'package:apartrent_management/features/invoices/domain/invoice.dart';
import 'package:apartrent_management/features/settings/data/audit_log_repository_impl.dart';
import 'package:apartrent_management/features/settings/data/settings_repository_impl.dart';
import 'package:apartrent_management/features/units/data/unit_repository_impl.dart';
import 'package:apartrent_management/features/units/domain/apartment_unit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<AppDatabase> openInMemoryDb() async {
    return AppDatabase(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
  }

  group('Clean Empty Initial State, Single Admin & DB v1->v2 Migration', () {
    test('starts completely empty for units/invoices/logs with ONLY 1 Admin account', () async {
      final db = await openInMemoryDb();
      addTearDown(db.close);

      final userRepo = SqliteUserRepository(db);
      final unitRepo = SqliteUnitRepository(db);
      final invoiceRepo = SqliteInvoiceRepository(db);
      final auditRepo = SqliteAuditLogRepository(db);

      final users = await userRepo.getAllUsers();
      expect(users.length, 1);
      expect(users.first.role, UserRole.admin);
      expect(users.first.email, 'admin@apartrent.id');

      expect(RbacGuard.can(UserRole.admin, AppPermission.manageUnits), isTrue);
      expect(
        RbacGuard.can(UserRole.admin, AppPermission.accessSettings),
        isTrue,
      );
      expect(RbacGuard.canUser(null, AppPermission.accessSettings), isFalse);

      final units = await unitRepo.getUnits();
      expect(units, isEmpty);

      final invoices = await invoiceRepo.getInvoices();
      expect(invoices.items, isEmpty);
      expect(invoices.totalCount, 0);

      final logs = await auditRepo.getLogs();
      expect(logs, isEmpty);
    });

    test('migrates v1 database cleanly to v2: deletes finance_staff, keeps Admin & units, adds payment dates', () async {
      final shmDir = Directory('/dev/shm');
      final baseTempDir = Platform.isLinux && await shmDir.exists()
          ? shmDir
          : Directory.systemTemp;
      final tempDir = await baseTempDir.createTemp('apartrent_mig_test_');
      final dbPath = p.join(tempDir.path, 'legacy_v1.db');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      // Simulate an existing v1 database from v1.1.0 with 1 Admin + 4 Staff + 1 Unit
      final legacyDb = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
                CREATE TABLE users (
                  id TEXT PRIMARY KEY,
                  name TEXT NOT NULL,
                  email TEXT NOT NULL UNIQUE,
                  role TEXT NOT NULL,
                  pin TEXT NOT NULL,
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
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                )
              ''');
            final now = DateTime.now().toIso8601String();
            await db.insert('users', {
              'id': 'usr_admin_1',
              'name': 'Admin Khusus',
              'email': 'owner@apartrent.id',
              'role': 'admin',
              'pin': '654321',
              'updated_at': now,
            });
            for (var i = 1; i <= 4; i++) {
              await db.insert('users', {
                'id': 'usr_staff_$i',
                'name': 'Staf Keuangan $i',
                'email': 'staf$i@apartrent.id',
                'role': 'finance_staff',
                'pin': '123456',
                'updated_at': now,
              });
            }
            await db.insert('units', {
              'id': 'unit_legacy_1',
              'unit_number': 'A-501',
              'tower': 'Tower A',
              'floor': 5,
              'unit_type': '1BR',
              'tenant_name': 'Siti Aminah',
              'tenant_phone': '08123456789',
              'tenant_email': 'siti@example.com',
              'monthly_rent': 4000000,
              'status': 'occupied',
              'created_at': now,
              'updated_at': now,
            });
          },
        ),
      );
      await legacyDb.close();

      // Reopen with v2 AppDatabase -> triggers _onUpgrade
      final upgradedAppDb = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: dbPath,
      );
      addTearDown(upgradedAppDb.close);

      final rawDb = await upgradedAppDb.database;
      final allUserRows = await rawDb.query('users');
      expect(allUserRows.length, 1);
      expect(allUserRows.first['email'], 'owner@apartrent.id');

      final unitRepo = SqliteUnitRepository(upgradedAppDb);
      final units = await unitRepo.getUnits();
      expect(units.length, 1);
      expect(units.first.unitNumber, 'A-501');

      // Verify new date columns can be saved on migrated unit
      await unitRepo.upsertUnit(
        units.first.copyWith(
          paymentDueDate: DateTime(2026, 12, 15),
          lastPaymentDate: DateTime(2026, 12, 12),
        ),
      );
      final refreshed = await unitRepo.getById('unit_legacy_1');
      expect(refreshed?.paymentDueDate, DateTime(2026, 12, 15));
      expect(refreshed?.lastPaymentDate, DateTime(2026, 12, 12));
      expect(refreshed?.paidDaysDiffFromDue, -3);
    });
  });

  group('Bulk Generation, 25-Row Pagination, Unit Date Sync & Reset', () {
    test('generates bulk invoices for 60 occupied units, paginates 25/page, syncs unit payment date on settle, and clears cleanly', () async {
      final db = await openInMemoryDb();
      addTearDown(db.close);

      final unitRepo = SqliteUnitRepository(db);
      final invoiceRepo = SqliteInvoiceRepository(db);
      final settingsRepo = SqliteSettingsRepository(db);
      final userRepo = SqliteUserRepository(db);
      final now = DateTime.now();

      // Insert 60 occupied (each with explicit monthly due date on the 15th) + 5 vacant units
      for (var i = 1; i <= 65; i++) {
        final isOccupied = i <= 60;
        await unitRepo.upsertUnit(
          ApartmentUnit(
            id: 'u-$i',
            unitNumber: 'A-${100 + i}',
            tower: i <= 30 ? 'Tower A' : 'Tower B',
            floor: (i % 10) + 1,
            unitType: i % 3 == 0 ? '2BR' : (i % 2 == 0 ? '1BR' : 'Studio'),
            tenantName: isOccupied ? 'Penyewa $i' : '',
            tenantPhone: isOccupied
                ? '081200000${i.toString().padLeft(3, '0')}'
                : '',
            tenantEmail: isOccupied ? 'tenant$i@example.com' : '',
            monthlyRent: 3500000,
            status: isOccupied ? UnitStatus.occupied : UnitStatus.vacant,
            paymentDueDate: DateTime(2026, 11, 15),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      // First bulk generate creates 60 invoices honoring unit's due day (15th of 2026-12)
      final gen1 = await invoiceRepo.generateBulkForOccupiedUnits(
        period: '2026-12',
        dueDate: DateTime(2026, 12, 28),
      );
      expect(gen1.createdCount, 60);
      expect(gen1.skippedCount, 0);

      // Second bulk generate is idempotent (creates 0, skips 60)
      final gen2 = await invoiceRepo.generateBulkForOccupiedUnits(
        period: '2026-12',
        dueDate: DateTime(2026, 12, 28),
      );
      expect(gen2.createdCount, 0);
      expect(gen2.skippedCount, 60);

      // Verify 25 rows/page pagination: 25 + 25 + 10 = 60
      final page1 = await invoiceRepo.getInvoices(period: '2026-12', page: 1);
      final page2 = await invoiceRepo.getInvoices(period: '2026-12', page: 2);
      final page3 = await invoiceRepo.getInvoices(period: '2026-12', page: 3);
      expect(page1.totalCount, 60);
      expect(page1.totalPages, 3);
      expect(page1.items.length, 25);
      expect(page2.items.length, 25);
      expect(page3.items.length, 10);

      // Verify unit's recurring day (15) was applied to December 2026 invoice
      expect(page1.items.first.dueDate, DateTime(2026, 12, 15));

      // Mark 2 invoices paid -> verify unit's lastPaymentDate is automatically synced
      final firstInv = page1.items[0];
      final secondInv = page1.items[1];
      final paidDate = DateTime(2026, 12, 14, 15, 45);

      final paid1 = await invoiceRepo.markAsPaid(
        invoiceId: firstInv.id,
        midtransOrderId: 'ORD-1',
        midtransTransactionId: 'TX-1',
        paymentChannel: 'QRIS',
        paidAt: paidDate,
      );
      expect(paid1.status, InvoiceStatus.paid);
      expect(paid1.receiptNumber, startsWith('KWT/202612/'));

      final syncedUnit = await unitRepo.getById(firstInv.unitId);
      expect(syncedUnit?.paymentDueDate, DateTime(2026, 12, 15));
      expect(syncedUnit?.lastPaymentDate, DateTime(2026, 12, 14));

      await invoiceRepo.markAsPaid(
        invoiceId: secondInv.id,
        midtransOrderId: 'ORD-2',
        midtransTransactionId: 'TX-2',
        paymentChannel: 'VA BCA',
        paidAt: paidDate,
      );

      // Dashboard aggregation verifies occupancy, totals, and QRIS vs VA 50/50
      final dashboard = await invoiceRepo.getDashboardSummary('2026-12');
      expect(dashboard.unitCounts.total, 65);
      expect(dashboard.unitCounts.occupied, 60);
      expect(dashboard.totalBilledCount, 60);
      expect(dashboard.totalPaidCount, 2);
      expect(dashboard.totalPaidAmount, 7000000);
      expect(dashboard.channelBreakdown.qrisCount, 1);
      expect(dashboard.channelBreakdown.vaCount, 1);
      expect(dashboard.channelBreakdown.qrisPercentage, 50.0);

      // Clear operational data returns to clean empty while preserving the 1 Admin account
      await settingsRepo.clearAllOperationalData();
      expect((await unitRepo.getUnits()), isEmpty);
      expect((await invoiceRepo.getInvoices()).totalCount, 0);
      expect((await userRepo.getAllUsers()).length, 1);
    });
  });
}
