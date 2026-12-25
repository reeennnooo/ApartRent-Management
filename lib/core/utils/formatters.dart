import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final NumberFormat _rupiahNumber = NumberFormat('#,##0', 'id_ID');

  static const List<String> _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const List<String> _monthsFull = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static String rupiah(num amount) {
    final rounded = amount.round();
    final sign = rounded < 0 ? '-' : '';
    return '${sign}Rp ${_rupiahNumber.format(rounded.abs())}';
  }

  static String compactRupiah(num amount) {
    final abs = amount.abs().toDouble();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 1000000000) {
      return '${sign}Rp ${(abs / 1000000000).toStringAsFixed(1).replaceAll('.', ',')} M';
    }
    if (abs >= 1000000) {
      return '${sign}Rp ${(abs / 1000000).toStringAsFixed(1).replaceAll('.', ',')} jt';
    }
    if (abs >= 1000) {
      return '${sign}Rp ${(abs / 1000).toStringAsFixed(0)} rb';
    }
    return rupiah(amount);
  }

  static String date(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = _monthsShort[dt.month - 1];
    return '$day $month ${dt.year}';
  }

  /// Formats date with complete day, full Indonesian month name, and 4-digit year (e.g. "10 Desember 2026").
  static String fullDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = _monthsFull[dt.month - 1];
    return '$day $month ${dt.year}';
  }

  static String dateTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${date(dt)}, $hh:$mm';
  }

  static String isoDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  static String periodFromDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    return '${dt.year}-$m';
  }

  static String currentPeriod() => periodFromDate(DateTime.now());

  static String periodLabel(String period) {
    final parts = period.split('-');
    if (parts.length != 2) return period;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) {
      return period;
    }
    return '${_monthsFull[month - 1]} $year';
  }

  static String periodShortLabel(String period) {
    final parts = period.split('-');
    if (parts.length != 2) return period;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) {
      return period;
    }
    final shortYear = (year % 100).toString().padLeft(2, '0');
    return '${_monthsShort[month - 1]} $shortYear';
  }

  static List<String> lastMonthsPeriods(int count, {DateTime? anchor}) {
    final now = anchor ?? DateTime.now();
    return List.generate(count, (index) {
      final offset = count - 1 - index;
      final dt = DateTime(now.year, now.month - offset, 1);
      return periodFromDate(dt);
    });
  }

  static String normalizeIndonesianPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('0')) {
      return '62${digits.substring(1)}';
    }
    if (digits.startsWith('62')) {
      return digits;
    }
    return '62$digits';
  }

  static int parseRupiahInput(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  static String countdown(Duration remaining) {
    if (remaining.isNegative) return '00:00';
    final minutes = remaining.inMinutes.toString().padLeft(2, '0');
    final seconds = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
