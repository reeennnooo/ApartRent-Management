import 'package:url_launcher/url_launcher.dart';

import '../../features/invoices/domain/invoice.dart';
import '../../features/settings/domain/app_settings.dart';
import '../constants/app_constants.dart';
import '../network/api_client.dart';
import '../utils/formatters.dart';

class NotificationResult {
  const NotificationResult({
    required this.success,
    required this.channel,
    required this.message,
  });

  final bool success;
  final String channel;
  final String message;
}

/// Modular notification service for sending rental invoices via WhatsApp
/// (`wa.me` deep link / future WhatsApp Business API) and Email (`mailto:` /
/// future SMTP backend API).
class NotificationService {
  NotificationService(this._apiClient);

  final ApiClient _apiClient;

  String buildInvoiceMessage(Invoice invoice) {
    final buffer = StringBuffer()
      ..writeln(
        'Halo Yth. ${invoice.tenantName.isNotEmpty ? invoice.tenantName : 'Penyewa Unit ${invoice.unitNumber}'},',
      )
      ..writeln()
      ..writeln('Berikut rincian tagihan sewa bulanan ${AppConstants.appName}:')
      ..writeln('• No. Tagihan : ${invoice.invoiceNumber}')
      ..writeln(
        '• Unit / Tower: ${invoice.unitNumber} (${invoice.tower}, Lt. ${invoice.floor})',
      )
      ..writeln('• Periode     : ${AppFormatters.periodLabel(invoice.period)}')
      ..writeln('• Sewa Pokok  : ${AppFormatters.rupiah(invoice.baseRent)}');

    if (invoice.lateFee > 0) {
      buffer.writeln(
        '• Denda       : ${AppFormatters.rupiah(invoice.lateFee)}',
      );
    }

    buffer
      ..writeln('• Total Bayar : ${AppFormatters.rupiah(invoice.totalAmount)}')
      ..writeln('• Jatuh Tempo : ${AppFormatters.date(invoice.dueDate)}')
      ..writeln('• Status      : ${invoice.effectiveStatus.label}');

    if (invoice.vaNumber != null && invoice.vaNumber!.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Informasi Pembayaran Virtual Account:')
        ..writeln('• Bank   : ${invoice.vaBank ?? '-'}')
        ..writeln('• No. VA : ${invoice.vaNumber}');
    } else {
      buffer
        ..writeln()
        ..writeln(
          'Pembayaran dapat dilakukan melalui QRIS Dinamis atau Virtual Account (BCA, Mandiri, BNI, BRI) yang disediakan pengelola.',
        );
    }

    buffer
      ..writeln()
      ..writeln('Terima kasih atas kerjasamanya.')
      ..write(AppConstants.appName);

    return buffer.toString();
  }

  String buildEmailSubject(Invoice invoice) {
    return 'Tagihan Sewa Unit ${invoice.unitNumber} - ${AppFormatters.periodLabel(invoice.period)} (${invoice.invoiceNumber})';
  }

  Uri buildWhatsAppUri(Invoice invoice, {String? customMessage}) {
    final normalizedPhone = AppFormatters.normalizeIndonesianPhone(
      invoice.tenantPhone,
    );
    final body = customMessage ?? buildInvoiceMessage(invoice);
    return Uri.https('wa.me', '/$normalizedPhone', {'text': body});
  }

  Uri buildEmailUri(Invoice invoice, {String? customMessage}) {
    final subject = buildEmailSubject(invoice);
    final body = customMessage ?? buildInvoiceMessage(invoice);
    final query =
        'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}';
    return Uri(
      scheme: 'mailto',
      path: invoice.tenantEmail.trim(),
      query: query,
    );
  }

  Future<NotificationResult> sendViaWhatsApp(
    Invoice invoice, {
    String? customMessage,
  }) async {
    final normalizedPhone = AppFormatters.normalizeIndonesianPhone(
      invoice.tenantPhone,
    );
    if (normalizedPhone.isEmpty) {
      return const NotificationResult(
        success: false,
        channel: 'WhatsApp',
        message: 'Nomor HP/WhatsApp penyewa belum diisi pada Master Unit.',
      );
    }

    final uri = buildWhatsAppUri(invoice, customMessage: customMessage);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!launched) {
      return const NotificationResult(
        success: false,
        channel: 'WhatsApp',
        message: 'Tidak dapat membuka aplikasi WhatsApp atau browser di perangkat ini.',
      );
    }

    return NotificationResult(
      success: true,
      channel: 'WhatsApp',
      message: 'Tagihan diarahkan ke WhatsApp (+$normalizedPhone).',
    );
  }

  Future<NotificationResult> sendViaEmail(
    Invoice invoice, {
    String? customMessage,
  }) async {
    final email = invoice.tenantEmail.trim();
    if (email.isEmpty || !email.contains('@')) {
      return const NotificationResult(
        success: false,
        channel: 'Email',
        message: 'Alamat email penyewa belum valid pada Master Unit.',
      );
    }

    final uri = buildEmailUri(invoice, customMessage: customMessage);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!launched) {
      return const NotificationResult(
        success: false,
        channel: 'Email',
        message: 'Tidak ditemukan aplikasi email di perangkat ini.',
      );
    }

    return NotificationResult(
      success: true,
      channel: 'Email',
      message: 'Draft tagihan dibuka di aplikasi Email ($email).',
    );
  }

  /// Extension hook for future backend WhatsApp Business API / SMTP dispatch.
  Future<NotificationResult> dispatchViaBackendApi({
    required Invoice invoice,
    required String channel,
    required AppSettings settings,
  }) async {
    if (settings.apiBaseUrl.trim().isEmpty) {
      return NotificationResult(
        success: false,
        channel: channel,
        message: 'URL Backend API belum diatur pada menu Pengaturan.',
      );
    }
    await _apiClient.postJson(
      '${settings.apiBaseUrl.trim()}/notifications/invoice',
      body: {
        'invoice_id': invoice.id,
        'invoice_number': invoice.invoiceNumber,
        'channel': channel,
        'recipient_phone': AppFormatters.normalizeIndonesianPhone(
          invoice.tenantPhone,
        ),
        'recipient_email': invoice.tenantEmail,
        'message': buildInvoiceMessage(invoice),
      },
    );
    return NotificationResult(
      success: true,
      channel: channel,
      message: 'Permintaan kirim $channel dikirim ke server backend.',
    );
  }
}
