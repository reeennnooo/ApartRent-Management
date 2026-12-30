import 'package:apartrent_management/core/network/api_client.dart';
import 'package:apartrent_management/core/services/csv_export_service.dart';
import 'package:apartrent_management/core/services/midtrans_service.dart';
import 'package:apartrent_management/core/services/midtrans_webhook_handler.dart';
import 'package:apartrent_management/core/services/notification_service.dart';
import 'package:apartrent_management/core/services/pdf_receipt_service.dart';
import 'package:apartrent_management/features/invoices/domain/invoice.dart';
import 'package:apartrent_management/features/settings/domain/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Invoice sampleInvoice() {
    final now = DateTime(2026, 12, 10, 10, 30);
    return Invoice(
      id: 'inv-1',
      invoiceNumber: 'INV/202612/A1205-0001',
      unitId: 'unit-1',
      unitNumber: 'A-1205',
      tower: 'Tower A',
      floor: 12,
      tenantName: 'Budi Santoso',
      tenantPhone: '081234567890',
      tenantEmail: 'budi@example.com',
      period: '2026-12',
      baseRent: 4500000,
      lateFee: 50000,
      totalAmount: 4550000,
      dueDate: DateTime(2026, 12, 10),
      status: InvoiceStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('MidtransService & MidtransWebhookHandler', () {
    test('creates simulated dynamic QRIS with 15-minute expiry', () async {
      final service = MidtransService(ApiClient());
      final invoice = sampleInvoice();
      final settings = AppSettings.defaults();

      final charge = await service.createQrisCharge(
        invoice: invoice,
        settings: settings,
      );

      expect(charge.isSimulated, isTrue);
      expect(charge.paymentChannel, 'QRIS');
      expect(charge.qrisPayload, isNotNull);
      expect(charge.qrisPayload!.contains('ID.CO.QRIS'), isTrue);
      expect(charge.qrisExpiresAt, isNotNull);
      final minutesDiff = charge.qrisExpiresAt!
          .difference(DateTime.now())
          .inMinutes;
      expect(minutesDiff, inInclusiveRange(13, 15));
    });

    test('creates Virtual Account for BCA, Mandiri, BNI, BRI', () async {
      final service = MidtransService(ApiClient());
      final invoice = sampleInvoice();
      final settings = AppSettings.defaults();

      for (final bank in ['BCA', 'Mandiri', 'BNI', 'BRI']) {
        final charge = await service.createVirtualAccount(
          invoice: invoice,
          bank: bank,
          settings: settings,
        );
        expect(charge.paymentChannel, 'VA $bank');
        expect(charge.vaBank, bank);
        expect(charge.vaNumber, isNotNull);
        expect(charge.vaNumber!.length, greaterThanOrEqualTo(12));
      }
    });

    test('verifies SHA-512 webhook signature and rejects tampered payload', () {
      const handler = MidtransWebhookHandler();
      final invoice = sampleInvoice();
      final settings = AppSettings.defaults().copyWith(
        midtransServerKey: 'SB-Mid-server-test-key-123',
      );

      final payload = handler.buildSimulatedSettlementPayload(
        invoice: invoice,
        settings: settings,
        paymentChannel: 'VA BCA',
      );

      final validResult = handler.parseAndVerify(
        payload: payload,
        settings: settings,
      );
      expect(validResult.isSignatureValid, isTrue);
      expect(validResult.isSettled, isTrue);
      expect(validResult.paymentChannel, 'VA BCA');
      expect(validResult.grossAmount, 4550000);

      final tamperedPayload = Map<String, dynamic>.from(payload)
        ..['gross_amount'] = '100.00';
      final tamperedResult = handler.parseAndVerify(
        payload: tamperedPayload,
        settings: settings,
      );
      expect(tamperedResult.isSignatureValid, isFalse);
    });
  });

  group('NotificationService, PdfReceiptService & CsvExportService', () {
    test('builds valid WhatsApp wa.me and Email mailto URIs', () {
      final notification = NotificationService(ApiClient());
      final invoice = sampleInvoice();

      final waUri = notification.buildWhatsAppUri(invoice);
      expect(waUri.scheme, 'https');
      expect(waUri.host, 'wa.me');
      expect(waUri.path, '/6281234567890');
      expect(waUri.queryParameters['text'], contains('A-1205'));
      expect(
        waUri.queryParameters['text'],
        contains('PT Sahabat Sakinah Amanah'),
      );
      expect(waUri.queryParameters['text'], contains('terima kasih'));

      final emailUri = notification.buildEmailUri(invoice);
      expect(emailUri.scheme, 'mailto');
      expect(emailUri.path, 'budi@example.com');
      expect(emailUri.query, contains('subject='));
    });

    test('generates valid PDF receipt bytes and UTF-8 CSV content', () async {
      final paidInvoice = sampleInvoice().copyWith(
        status: InvoiceStatus.paid,
        paymentChannel: 'QRIS',
        midtransOrderId: 'AR-202612-A1205-QRIS-123',
        midtransTransactionId: 'MT-999888',
        receiptNumber: 'KWT/202612/0001-01',
        paidAt: DateTime(2026, 12, 10, 14, 15),
      );

      const pdfService = PdfReceiptService();
      final pdfBytes = await pdfService.buildReceiptBytes(paidInvoice);
      expect(pdfBytes.length, greaterThan(500));
      // PDF files start with "%PDF"
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

      const csvService = CsvExportService();
      final csv = csvService.buildCsvContent([paidInvoice]);
      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains('No Kuitansi'));
      expect(csv, contains('KWT/202612/0001-01'));
      expect(csv, contains('MT-999888'));
      expect(csv, contains('4550000'));
    });
  });
}
