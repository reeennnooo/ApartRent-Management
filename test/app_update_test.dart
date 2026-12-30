import 'package:apartrent_management/app.dart';
import 'package:apartrent_management/core/database/app_database.dart';
import 'package:apartrent_management/core/network/api_client.dart';
import 'package:apartrent_management/core/providers/core_providers.dart';
import 'package:apartrent_management/core/services/app_update_service.dart';
import 'package:apartrent_management/features/invoices/presentation/auto_wa_reminder_controller.dart';
import 'package:apartrent_management/features/update/domain/app_update_info.dart';
import 'package:apartrent_management/features/update/presentation/update_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient(this.mockResponse);

  final Map<String, dynamic> mockResponse;

  @override
  Future<Map<String, dynamic>> getJson(
    String urlOrPath, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    return mockResponse;
  }
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('SemverComparator', () {
    test('detects newer semantic versions accurately', () {
      expect(
        SemverComparator.isNewerVersion(latest: 'v1.2.0', current: '1.1.0'),
        isTrue,
      );
      expect(
        SemverComparator.isNewerVersion(latest: 'v1.10.0', current: '1.2.0'),
        isTrue,
      );
      expect(
        SemverComparator.isNewerVersion(latest: 'v2.0.0', current: '1.9.9'),
        isTrue,
      );
      expect(
        SemverComparator.isNewerVersion(latest: 'v1.1.0', current: '1.1.0'),
        isFalse,
      );
      expect(
        SemverComparator.isNewerVersion(latest: 'v1.0.9', current: '1.1.0'),
        isFalse,
      );
      expect(
        SemverComparator.isNewerVersion(
          latest: 'v1.1.0+3',
          current: '1.1.0',
          currentBuildNumber: '2',
        ),
        isTrue,
      );
    });
  });

  group('AppUpdateService', () {
    test(
      'parses GitHub latest release response and detects APK asset',
      () async {
        final fakeApi = _FakeApiClient({
          'tag_name': 'v1.2.0',
          'name': 'ApartRent Management v1.2.0',
          'body': '- Perbaikan performa\n- Fitur baru',
          'html_url': 'https://github.com/reeennnooo/ApartRent-Management/releases/tag/v1.2.0',
          'published_at': '2026-12-25T10:00:00Z',
          'assets': [
            {
              'name': 'ApartRent-Management-v1.2.0.aab',
              'size': 61000000,
              'browser_download_url': 'https://github.com/reeennnooo/ApartRent-Management/releases/download/v1.2.0/ApartRent-Management-v1.2.0.aab',
            },
            {
              'name': 'ApartRent-Management-v1.2.0.apk',
              'size': 63500000,
              'browser_download_url': 'https://github.com/reeennnooo/ApartRent-Management/releases/download/v1.2.0/ApartRent-Management-v1.2.0.apk',
            },
          ],
        });

        final service = AppUpdateService(
          fakeApi,
          versionLoader: () async => (version: '1.1.0', buildNumber: '2'),
        );

        final info = await service.checkForUpdate();
        expect(info.hasUpdate, isTrue);
        expect(info.currentVersion, '1.1.0');
        expect(info.latestVersion, '1.2.0');
        expect(info.tagName, 'v1.2.0');
        expect(info.hasDirectApk, isTrue);
        expect(info.apkFileName, 'ApartRent-Management-v1.2.0.apk');
        expect(info.apkSizeBytes, 63500000);
      },
    );
  });

  testWidgets(
    'displays automatic in-app update dialog and persistent banner when newer GitHub release exists',
    (tester) async {
      final inMemoryDb = AppDatabase(
        factory: databaseFactoryFfi,
        customPath: inMemoryDatabasePath,
      );
      await tester.runAsync(() => inMemoryDb.database);
      addTearDown(() async {
        await tester.runAsync(inMemoryDb.close);
      });

      final fakeUpdateService = AppUpdateService(
        _FakeApiClient({
          'tag_name': 'v1.2.0',
          'name': 'ApartRent Management v1.2.0',
          'body': 'Pembaruan otomatis tanpa uninstall.',
          'html_url': 'https://github.com/reeennnooo/ApartRent-Management/releases/tag/v1.2.0',
          'assets': [
            {
              'name': 'ApartRent-Management-v1.2.0.apk',
              'size': 62914560,
              'browser_download_url': 'https://github.com/reeennnooo/ApartRent-Management/releases/download/v1.2.0/ApartRent-Management-v1.2.0.apk',
            },
          ],
        }),
        versionLoader: () async => (version: '1.1.0', buildNumber: '2'),
      );

      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 35)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(inMemoryDb),
            appUpdateServiceProvider.overrideWithValue(fakeUpdateService),
            autoCheckUpdatesProvider.overrideWithValue(true),
            autoRunWaCheckOnStartupProvider.overrideWithValue(false),
          ],
          child: const ApartRentApp(),
        ),
      );
      await settle();

      // Quick-login as Admin Utama
      await tester.ensureVisible(find.text('Admin Utama'));
      await tester.tap(find.text('Admin Utama'));
      await settle();

      // Auto-check triggers UpdateDialog automatically
      expect(find.text('Update Aplikasi Tersedia'), findsOneWidget);
      expect(find.textContaining('v1.2.0'), findsWidgets);
      expect(
        find.textContaining('Update langsung tanpa uninstall'),
        findsWidgets,
      );

      // Dismiss dialog -> persistent UpdateNotificationBanner remains visible
      await tester.tap(find.text('Nanti Saja'));
      await settle();

      expect(find.text('Pembaruan v1.2.0 tersedia!'), findsOneWidget);
    },
  );
}
