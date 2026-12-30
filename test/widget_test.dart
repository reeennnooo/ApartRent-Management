import 'package:apartrent_management/app.dart';
import 'package:apartrent_management/core/database/app_database.dart';
import 'package:apartrent_management/core/providers/core_providers.dart';
import 'package:apartrent_management/features/invoices/presentation/auto_wa_reminder_controller.dart';
import 'package:apartrent_management/features/units/data/unit_repository_impl.dart';
import 'package:apartrent_management/features/units/domain/apartment_unit.dart';
import 'package:apartrent_management/features/update/presentation/update_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  Future<void> settleWithAsyncDb(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets(
    'shows single Admin login without finance staff, 5 tabs, and full unit payment deadline & paid date indicators',
    (tester) async {
      final inMemoryDb = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      await tester.runAsync(() => inMemoryDb.database);
      addTearDown(() async {
        await tester.runAsync(inMemoryDb.close);
      });

      // Seed one unit with full day/month/year payment deadline & tenant payment date to verify display
      final unitRepo = SqliteUnitRepository(inMemoryDb);
      final now = DateTime(2026, 12, 10);
      await tester.runAsync(
        () => unitRepo.upsertUnit(
          ApartmentUnit(
            id: 'unit-ui-1',
            unitNumber: 'A-1205',
            tower: 'Tower A',
            floor: 12,
            unitType: '1BR',
            tenantName: 'Budi Santoso',
            tenantPhone: '081234567890',
            tenantEmail: 'budi@example.com',
            monthlyRent: 4500000,
            status: UnitStatus.occupied,
            paymentDueDate: DateTime(2026, 12, 10),
            lastPaymentDate: DateTime(2026, 12, 8),
            createdAt: now,
            updatedAt: now,
          ),
        ),
      );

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
      await settleWithAsyncDb(tester);

      // Verify Login screen shows ONLY the 1 Admin account (no Finance Staff)
      expect(find.text('ApartRent Management'), findsOneWidget);
      expect(find.text('Admin Utama'), findsOneWidget);
      expect(find.text('Staf Keuangan 1'), findsNothing);

      // Quick-login as Admin Utama
      await tester.ensureVisible(find.text('Admin Utama'));
      await tester.tap(find.text('Admin Utama'));
      await settleWithAsyncDb(tester);

      // Admin sees all 5 tabs
      expect(find.text('Dasbor'), findsOneWidget);
      expect(find.text('Tagihan'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('Unit'), findsOneWidget);
      expect(find.text('Pengaturan'), findsOneWidget);

      // Navigate to Unit tab and verify full day/month/year deadline & tenant payment date indicators
      await tester.tap(find.text('Unit'));
      await settleWithAsyncDb(tester);

      expect(find.text('A-1205'), findsOneWidget);
      expect(find.text('Batas Pembayaran Setiap Bulan'), findsOneWidget);
      expect(find.text('10 Desember 2026'), findsOneWidget);
      expect(
        find.text('Jatuh tempo rutin setiap tanggal 10 tiap bulan'),
        findsOneWidget,
      );
      expect(find.text('Pembayaran Dilakukan Penyewa'), findsOneWidget);
      expect(find.text('08 Desember 2026'), findsOneWidget);
      expect(find.text('Tepat Waktu'), findsOneWidget);
    },
  );
}
