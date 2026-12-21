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

  group('Clean Empty Initial State & RBAC', () {
    test('starts completely empty for units/invoices/logs with 1 Admin + 4 Staff accounts', () async {
      final db = await openInMemoryDb();
      addTearDown(db.close);

      final userRepo = SqliteUserRepository(db);
      final unitRepo = SqliteUnitRepository(db);
      final invoiceRepo = SqliteInvoiceRepository(db);
      final auditRepo = SqliteAuditLogRepository(db);

      final users = await userRepo.getAllUsers();
      expect(users.length, 5);
      expect(users.where((u) => u.role == UserRole.admin).length, 1);
      expect(users.where((u) => u.role == UserRole.financeStaff).length, 4);

      final units = await unitRepo.getUnits();
      expect(units, isEmpty);

      final invoices = await invoiceRepo.getInvoices();
      expect(invoices.items, isEmpty);
      expect(invoices.totalCount, 0);

      final logs = await auditRepo.getLogs();
      expect(logs, isEmpty);
    });

    test('enforces strict RBAC matrix between Admin and Finance Staff', () {
      expect(RbacGuard.can(UserRole.admin, AppPermission.manageUnits), isTrue);
      expect(
        RbacGuard.can(UserRole.admin, AppPermission.accessSettings),
        isTrue,
      );
      expect(
        RbacGuard.can(UserRole.admin, AppPermission.deleteInvoice),
        isTrue,
      );

      // Finance staff permissions
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.viewDashboard),
        isTrue,
      );
      expect(
        RbacGuard.can(
          UserRole.financeStaff,
          AppPermission.generateBulkInvoices,
        ),
        isTrue,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.sendInvoice),
        isTrue,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.showPaymentGateway),
        isTrue,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.exportReceiptAndCsv),
        isTrue,
      );

      // Finance staff forbidden actions
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.manageUnits),
        isFalse,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.deleteInvoice),
        isFalse,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.reviseInvoice),
        isFalse,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.accessSettings),
        isFalse,
      );
      expect(
        RbacGuard.can(UserRole.financeStaff, AppPermission.resetData),
        isFalse,
      );
    });
  });

  group('Bulk Generation, 25-Row Pagination, Settlement & Reset', () {
    test('generates bulk invoices for 60 occupied units, paginates 25/page, settles, and clears cleanly', () async {
      final db = await openInMemoryDb();
      addTearDown(db.close);

      final unitRepo = SqliteUnitRepository(db);
      final invoiceRepo = SqliteInvoiceRepository(db);
      final settingsRepo = SqliteSettingsRepository(db);
      final userRepo = SqliteUserRepository(db);
      final now = DateTime.now();

      // Insert 60 occupied + 5 vacant units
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
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      // First bulk generate creates 60 invoices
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

      // Mark 2 invoices paid (1 QRIS, 1 VA BCA)
      final firstInv = page1.items[0];
      final secondInv = page1.items[1];

      final paid1 = await invoiceRepo.markAsPaid(
        invoiceId: firstInv.id,
        midtransOrderId: 'ORD-1',
        midtransTransactionId: 'TX-1',
        paymentChannel: 'QRIS',
        paidAt: now,
      );
      expect(paid1.status, InvoiceStatus.paid);
      expect(paid1.receiptNumber, startsWith('KWT/202612/'));

      await invoiceRepo.markAsPaid(
        invoiceId: secondInv.id,
        midtransOrderId: 'ORD-2',
        midtransTransactionId: 'TX-2',
        paymentChannel: 'VA BCA',
        paidAt: now,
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

      // Clear operational data returns to clean empty while preserving 5 users
      await settingsRepo.clearAllOperationalData();
      expect((await unitRepo.getUnits()), isEmpty);
      expect((await invoiceRepo.getInvoices()).totalCount, 0);
      expect((await userRepo.getAllUsers()).length, 5);
    });
  });
}
