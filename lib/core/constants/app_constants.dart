import 'package:material_ui/material_ui.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'ApartRent Management';
  static const String appSubtitle = 'Manajemen Sewa Apartemen Bulanan';

  // Brand Palette
  static const Color navyHeader = Color(0xFF0B1B32);
  static const Color navyPrimary = Color(0xFF142F55);
  static const Color softBackground = Color(0xFFF0F4F9);
  static const Color surfaceWhite = Color(0xFFFFFFFF);

  // Status Colors
  static const Color statusPaid = Color(0xFF10B981);
  static const Color statusPending = Color(0xFFF59E0B);
  static const Color statusOverdue = Color(0xFFF43F5E);

  // Neutral Palette
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color borderColor = Color(0xFFE2E8F0);
  static const Color dividerColor = Color(0xFFE8EEF5);

  // Business Rules
  static const int invoicePageSize = 25;
  static const Duration qrisValidityDuration = Duration(minutes: 15);
  static const int defaultDueDay = 10;
  static const int defaultLateFee = 50000;
  static const String defaultPin = '123456';
  static const String defaultCompanyName = 'PT Sahabat Sakinah Amanah';
  static const int defaultAutoWaDaysBefore = 2;
  static const int defaultAutoWaSendHour = 9;

  static const List<String> unitTypes = ['Studio', '1BR', '2BR'];
  static const List<String> vaBanks = ['BCA', 'Mandiri', 'BNI', 'BRI'];

  // GitHub Releases In-App Update Source
  static const String githubOwner = 'reeennnooo';
  static const String githubRepo = 'ApartRent-Management';
  static const String githubReleasesLatestApiUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const String githubReleasesPageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases';
}
