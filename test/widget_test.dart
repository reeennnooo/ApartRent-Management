import 'package:apartrent_management/app.dart';
import 'package:apartrent_management/core/database/app_database.dart';
import 'package:apartrent_management/core/providers/core_providers.dart';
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
    'renders LoginScreen with 5 default accounts and enforces 5-tab Admin vs 4-tab Finance Staff navigation',
    (tester) async {
      final inMemoryDb = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      await tester.runAsync(() => inMemoryDb.database);
      addTearDown(() async {
        await tester.runAsync(inMemoryDb.close);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(inMemoryDb),
            autoCheckUpdatesProvider.overrideWithValue(false),
          ],
          child: const ApartRentApp(),
        ),
      );
      await settleWithAsyncDb(tester);

      // Verify Login screen with brand & default accounts
      expect(find.text('ApartRent Management'), findsOneWidget);
      expect(find.text('Admin Utama'), findsOneWidget);
      expect(find.text('Staf Keuangan 1'), findsOneWidget);

      // Quick-login as Admin Utama
      await tester.ensureVisible(find.text('Admin Utama'));
      await tester.tap(find.text('Admin Utama'));
      await settleWithAsyncDb(tester);

      // Admin sees all 5 tabs including Pengaturan
      expect(find.text('Dasbor'), findsOneWidget);
      expect(find.text('Tagihan'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('Unit'), findsOneWidget);
      expect(find.text('Pengaturan'), findsOneWidget);

      // Switch role via AppBar chip to Staf Keuangan 1
      await tester.tap(find.text('Admin'));
      await settleWithAsyncDb(tester);
      await tester.tap(find.text('Staf Keuangan 1'));
      await settleWithAsyncDb(tester);

      // Finance Staff CANNOT see/open Pengaturan tab
      expect(find.text('Dasbor'), findsOneWidget);
      expect(find.text('Tagihan'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('Unit'), findsOneWidget);
      expect(find.text('Pengaturan'), findsNothing);

      // Navigate to Unit tab and verify Finance Staff sees Read-Only banner
      await tester.tap(find.text('Unit'));
      await settleWithAsyncDb(tester);
      expect(
        find.textContaining('Mode Baca Saja (Staf Keuangan)'),
        findsOneWidget,
      );
    },
  );
}
