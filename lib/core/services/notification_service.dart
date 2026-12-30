import 'package:url_launcher/url_launcher.dart';

import '../../features/invoices/domain/invoice.dart';
import '../../features/settings/domain/app_settings.dart';
import '../../features/units/domain/apartment_unit.dart';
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

/// Modular notification service for sending rental invoices and H-2 automatic
/// reminders via WhatsApp (`wa.me` deep link, Fonnte API, or custom WA Business
/// REST API) and Email (`mailto:`).
class NotificationService {
  NotificationService(this._apiClient);

  final ApiClient _apiClient;

  /// Builds a polite Indonesian billing / H-2 reminder message starting with a
  /// greeting from PT Sahabat Sakinah Amanah, explaining all tenant & rent
  /// details clearly, and closing with thank-you remarks.
  String buildInvoiceMessage(
    Invoice invoice, {
    String companyName = AppConstants.defaultCompanyName,
    int? daysUntilDue,
  }) {
    final senderCompany = companyName.trim().isNotEmpty
        ? companyName.trim()
        : AppConstants.defaultCompanyName;
    final tenantLabel = invoice.tenantName.trim().isNotEmpty
        ? invoice.tenantName.trim()
        : 'Penyewa Unit ${invoice.unitNumber}';

    final int effectiveDays;
    if (daysUntilDue != null) {
      effectiveDays = daysUntilDue;
    } else {
      final now = DateTime.now();
      final todayOnly = DateTime(now.year, now.month, now.day);
      final dueOnly = DateTime(
        invoice.dueDate.year,
        invoice.dueDate.month,
        invoice.dueDate.day,
      );
      effectiveDays = dueOnly.difference(todayOnly).inDays;
    }

    final timingSentence = switch (effectiveDays) {
      > 1 =>
        'Dengan hormat, kami mengingatkan bahwa tagihan sewa apartemen Bapak/Ibu akan jatuh tempo dalam *$effectiveDays hari lagi*. Berikut rincian data tagihan Anda:',
      1 => 'Dengan hormat, kami mengingatkan bahwa tagihan sewa apartemen Bapak/Ibu akan jatuh tempo *besok (1 hari lagi)*. Berikut rincian data tagihan Anda:',
      0 => 'Dengan hormat, kami mengingatkan bahwa tagihan sewa apartemen Bapak/Ibu jatuh tempo pada *hari ini*. Berikut rincian data tagihan Anda:',
      _ =>
        'Dengan hormat, kami menginformasikan rincian tagihan sewa apartemen Bapak/Ibu yang telah melewati batas waktu pembayaran (${effectiveDays.abs()} hari):',
    };

    final buffer = StringBuffer()
      ..writeln("Assalamu'alaikum warahmatullahi wabarakatuh.")
      ..writeln('Salam hangat dari *$senderCompany*.')
      ..writeln()
      ..writeln('Yth. Bapak/Ibu $tenantLabel,')
      ..writeln(
        'Semoga Bapak/Ibu beserta keluarga senantiasa dalam keadaan sehat dan penuh keberkahan.',
      )
      ..writeln()
      ..writeln(timingSentence)
      ..writeln()
      ..writeln('• Nomor Tagihan : ${invoice.invoiceNumber}')
      ..writeln(
        '• Nomor Unit    : ${invoice.unitNumber} (${invoice.tower}, Lantai ${invoice.floor})',
      )
      ..writeln('• Nama Penyewa  : $tenantLabel')
      ..writeln(
        '• Periode Sewa  : ${AppFormatters.periodLabel(invoice.period)}',
      )
      ..writeln('• Sewa Pokok    : ${AppFormatters.rupiah(invoice.baseRent)}');

    if (invoice.lateFee > 0) {
      buffer.writeln(
        '• Denda         : ${AppFormatters.rupiah(invoice.lateFee)}',
      );
    }

    buffer
      ..writeln(
        '• Total Tagihan : *${AppFormatters.rupiah(invoice.totalAmount)}*',
      )
      ..writeln(
        '• Batas Bayar   : *${AppFormatters.fullDate(invoice.dueDate)}*',
      );

    if (invoice.vaNumber != null && invoice.vaNumber!.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Informasi Pembayaran Virtual Account:')
        ..writeln('• Bank   : ${invoice.vaBank ?? '-'}')
        ..writeln('• No. VA : ${invoice.vaNumber}');
    }

    buffer
      ..writeln()
      ..writeln(
        'Mohon kesediaannya untuk melakukan pembayaran sebelum tanggal jatuh tempo tersebut melalui QRIS Dinamis atau Virtual Account (BCA, Mandiri, BNI, BRI) yang telah disediakan. Apabila Bapak/Ibu sudah melakukan pembayaran, mohon abaikan pesan pengingat ini atau kirimkan bukti transfer kepada kami.',
      )
      ..writeln()
      ..writeln(
        'Atas perhatian, kepercayaan, dan kerja sama yang baik dari Bapak/Ibu, kami ucapkan terima kasih.',
      )
      ..writeln()
      ..writeln("Wassalamu'alaikum warahmatullahi wabarakatuh.")
      ..writeln('Hormat kami,')
      ..write('*$senderCompany*');

    return buffer.toString();
  }

  /// Builds the same polite PT Sahabat Sakinah Amanah H-2 reminder message
  /// directly from an occupied [ApartmentUnit] when an invoice has not yet been
  /// generated for that month.
  String buildUnitReminderMessage(
    ApartmentUnit unit, {
    required DateTime dueDate,
    String companyName = AppConstants.defaultCompanyName,
    int daysUntilDue = AppConstants.defaultAutoWaDaysBefore,
  }) {
    final senderCompany = companyName.trim().isNotEmpty
        ? companyName.trim()
        : AppConstants.defaultCompanyName;
    final tenantLabel = unit.tenantName.trim().isNotEmpty
        ? unit.tenantName.trim()
        : 'Penyewa Unit ${unit.unitNumber}';
    final period = AppFormatters.periodFromDate(dueDate);

    final buffer = StringBuffer()
      ..writeln("Assalamu'alaikum warahmatullahi wabarakatuh.")
      ..writeln('Salam hangat dari *$senderCompany*.')
      ..writeln()
      ..writeln('Yth. Bapak/Ibu $tenantLabel,')
      ..writeln(
        'Semoga Bapak/Ibu beserta keluarga senantiasa dalam keadaan sehat dan penuh keberkahan.',
      )
      ..writeln()
      ..writeln(
        daysUntilDue > 0
            ? 'Dengan hormat, kami mengingatkan bahwa pembayaran sewa apartemen Bapak/Ibu akan jatuh tempo dalam *$daysUntilDue hari lagi*. Berikut rincian data sewa Anda:'
            : 'Dengan hormat, kami mengingatkan rincian jadwal pembayaran sewa apartemen Bapak/Ibu:',
      )
      ..writeln()
      ..writeln(
        '• Nomor Unit    : ${unit.unitNumber} (${unit.tower}, Lantai ${unit.floor}, Tipe ${unit.unitType})',
      )
      ..writeln('• Nama Penyewa  : $tenantLabel')
      ..writeln('• Periode Sewa  : ${AppFormatters.periodLabel(period)}')
      ..writeln('• Tarif Sewa    : *${AppFormatters.rupiah(unit.monthlyRent)}*')
      ..writeln('• Batas Bayar   : *${AppFormatters.fullDate(dueDate)}*')
      ..writeln()
      ..writeln(
        'Mohon kesediaannya untuk melakukan pembayaran sebelum tanggal jatuh tempo tersebut melalui QRIS Dinamis atau Virtual Account (BCA, Mandiri, BNI, BRI) yang telah disediakan. Apabila Bapak/Ibu sudah melakukan pembayaran, mohon abaikan pesan pengingat ini atau kirimkan bukti transfer kepada kami.',
      )
      ..writeln()
      ..writeln(
        'Atas perhatian, kepercayaan, dan kerja sama yang baik dari Bapak/Ibu, kami ucapkan terima kasih.',
      )
      ..writeln()
      ..writeln("Wassalamu'alaikum warahmatullahi wabarakatuh.")
      ..writeln('Hormat kami,')
      ..write('*$senderCompany*');

    return buffer.toString();
  }

  String buildEmailSubject(
    Invoice invoice, {
    String companyName = AppConstants.defaultCompanyName,
  }) {
    return '[$companyName] Tagihan Sewa Unit ${invoice.unitNumber} - ${AppFormatters.periodLabel(invoice.period)} (${invoice.invoiceNumber})';
  }

  Uri buildWhatsAppUriForPhone({
    required String phone,
    required String message,
  }) {
    final normalizedPhone = AppFormatters.normalizeIndonesianPhone(phone);
    return Uri.https('wa.me', '/$normalizedPhone', {'text': message});
  }

  Uri buildWhatsAppUri(Invoice invoice, {String? customMessage}) {
    final body = customMessage ?? buildInvoiceMessage(invoice);
    return buildWhatsAppUriForPhone(phone: invoice.tenantPhone, message: body);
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

  Future<NotificationResult> sendRawWhatsApp({
    required String phone,
    required String message,
  }) async {
    final normalizedPhone = AppFormatters.normalizeIndonesianPhone(phone);
    if (normalizedPhone.isEmpty) {
      return const NotificationResult(
        success: false,
        channel: 'WhatsApp',
        message: 'Nomor HP/WhatsApp penyewa belum diisi pada Master Unit.',
      );
    }

    final uri = buildWhatsAppUriForPhone(phone: phone, message: message);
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

  Future<NotificationResult> sendViaWhatsApp(
    Invoice invoice, {
    String? customMessage,
  }) async {
    return sendRawWhatsApp(
      phone: invoice.tenantPhone,
      message: customMessage ?? buildInvoiceMessage(invoice),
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

  /// Sends a WhatsApp message fully automatically through an HTTP WhatsApp
  /// Gateway (Fonnte API or Custom WA Business / REST webhook).
  Future<NotificationResult> sendViaWhatsAppGateway({
    required String phone,
    required String message,
    required AppSettings settings,
    String? referenceId,
  }) async {
    final normalizedPhone = AppFormatters.normalizeIndonesianPhone(phone);
    if (normalizedPhone.isEmpty) {
      return const NotificationResult(
        success: false,
        channel: 'WA Auto H-2',
        message: 'Nomor HP/WhatsApp penyewa kosong.',
      );
    }
    if (!settings.hasAutomatedWaGateway) {
      return const NotificationResult(
        success: false,
        channel: 'WA Auto H-2',
        message: 'Gateway WhatsApp otomatis belum dikonfigurasi.',
      );
    }

    final endpoint = settings.effectiveWaGatewayEndpoint;
    final token = settings.waGatewayToken.trim();

    if (settings.waGatewayProvider == WaGatewayProvider.fonnte) {
      await _apiClient.postJson(
        endpoint,
        body: {
          'target': normalizedPhone,
          'message': message,
          'countryCode': '62',
        },
        headers: {'Authorization': token},
      );
      return NotificationResult(
        success: true,
        channel: 'WA Auto H-2 (Fonnte)',
        message: 'Pengingat WA H-2 terkirim otomatis ke +$normalizedPhone.',
      );
    }

    await _apiClient.postJson(
      endpoint,
      body: {
        'to': normalizedPhone,
        'phone': normalizedPhone,
        'message': message,
        'company': settings.effectiveCompanyName,
        'reference_id': ?referenceId,
      },
      headers: {if (token.isNotEmpty) 'Authorization': 'Bearer $token'},
    );
    return NotificationResult(
      success: true,
      channel: 'WA Auto H-2 (API)',
      message: 'Pengingat WA H-2 terkirim otomatis ke +$normalizedPhone.',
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
        'message': buildInvoiceMessage(
          invoice,
          companyName: settings.effectiveCompanyName,
        ),
      },
    );
    return NotificationResult(
      success: true,
      channel: channel,
      message: 'Permintaan kirim $channel dikirim ke server backend.',
    );
  }
}
