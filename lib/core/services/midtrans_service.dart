import 'dart:math';

import '../../features/invoices/domain/invoice.dart';
import '../../features/settings/domain/app_settings.dart';
import '../constants/app_constants.dart';
import '../network/api_client.dart';

class MidtransChargeResult {
  const MidtransChargeResult({
    required this.orderId,
    required this.transactionId,
    required this.paymentChannel,
    required this.grossAmount,
    required this.isSimulated,
    this.qrisPayload,
    this.qrisExpiresAt,
    this.vaBank,
    this.vaNumber,
    this.billerCode,
    this.statusMessage,
  });

  final String orderId;
  final String transactionId;
  final String paymentChannel;
  final int grossAmount;
  final bool isSimulated;
  final String? qrisPayload;
  final DateTime? qrisExpiresAt;
  final String? vaBank;
  final String? vaNumber;
  final String? billerCode;
  final String? statusMessage;
}

class MidtransStatusResult {
  const MidtransStatusResult({
    required this.orderId,
    required this.transactionId,
    required this.transactionStatus,
    required this.statusCode,
    required this.grossAmount,
    required this.paymentType,
    required this.isSimulated,
    this.settlementTime,
  });

  final String orderId;
  final String transactionId;
  final String transactionStatus;
  final String statusCode;
  final String grossAmount;
  final String paymentType;
  final bool isSimulated;
  final DateTime? settlementTime;

  bool get isSettled =>
      transactionStatus == 'settlement' || transactionStatus == 'capture';
}

/// Service encapsulating Midtrans Core API / Snap payment initiation for
/// Dynamic QRIS (15-minute expiry) and Virtual Accounts (BCA, Mandiri, BNI, BRI).
///
/// Automatically falls back to deterministic local simulation when Midtrans
/// Server Key is not configured yet, enabling full offline testing.
class MidtransService {
  MidtransService(this._apiClient);

  final ApiClient _apiClient;

  String buildOrderId(Invoice invoice, String suffix) {
    final ts = DateTime.now().millisecondsSinceEpoch % 1000000;
    final cleanUnit = invoice.unitNumber.replaceAll(
      RegExp(r'[^A-Za-z0-9]'),
      '',
    );
    return 'AR-${invoice.period.replaceAll('-', '')}-$cleanUnit-$suffix-$ts';
  }

  /// Creates a Dynamic QRIS charge with a 15-minute expiry window.
  Future<MidtransChargeResult> createQrisCharge({
    required Invoice invoice,
    required AppSettings settings,
  }) async {
    final orderId = buildOrderId(invoice, 'QRIS');
    final now = DateTime.now();
    final expiresAt = now.add(AppConstants.qrisValidityDuration);

    if (settings.hasMidtransCredentials) {
      try {
        final payload = {
          'payment_type': 'qris',
          'transaction_details': {
            'order_id': orderId,
            'gross_amount': invoice.totalAmount,
          },
          'item_details': _buildItemDetails(invoice),
          'customer_details': _buildCustomerDetails(invoice),
          'qris': {'acquirer': 'gopay'},
          'custom_expiry': {
            'expiry_duration': AppConstants.qrisValidityDuration.inMinutes,
            'unit': 'minute',
          },
        };

        final response = await _apiClient.postJson(
          '${settings.midtransBaseUrl}/v2/charge',
          body: payload,
          headers: {
            'Authorization': ApiClient.basicAuthHeader(
              settings.midtransServerKey.trim(),
            ),
            if (settings.midtransWebhookUrl.trim().isNotEmpty)
              'X-Override-Notification': settings.midtransWebhookUrl.trim(),
          },
        );

        final qrString =
            _extractQrisString(response) ??
            _buildSimulatedQrisPayload(
              orderId: orderId,
              amount: invoice.totalAmount,
              unitNumber: invoice.unitNumber,
            );
        final expiryRaw = response['expiry_time'] as String?;
        final parsedExpiry = expiryRaw != null
            ? DateTime.tryParse(expiryRaw)
            : null;

        return MidtransChargeResult(
          orderId: (response['order_id'] as String?) ?? orderId,
          transactionId:
              (response['transaction_id'] as String?) ?? 'MT-$orderId',
          paymentChannel: 'QRIS',
          grossAmount: invoice.totalAmount,
          isSimulated: false,
          qrisPayload: qrString,
          qrisExpiresAt: parsedExpiry ?? expiresAt,
          statusMessage:
              (response['status_message'] as String?) ??
              'QRIS berhasil dibuat melalui Midtrans ${settings.midtransModeLabel}.',
        );
      } on ApiException catch (e) {
        return MidtransChargeResult(
          orderId: orderId,
          transactionId: 'SIM-QRIS-${now.millisecondsSinceEpoch}',
          paymentChannel: 'QRIS',
          grossAmount: invoice.totalAmount,
          isSimulated: true,
          qrisPayload: _buildSimulatedQrisPayload(
            orderId: orderId,
            amount: invoice.totalAmount,
            unitNumber: invoice.unitNumber,
          ),
          qrisExpiresAt: expiresAt,
          statusMessage:
              'Fallback simulasi lokal (Midtrans API: ${e.message}).',
        );
      }
    }

    return MidtransChargeResult(
      orderId: orderId,
      transactionId: 'SIM-QRIS-${now.millisecondsSinceEpoch}',
      paymentChannel: 'QRIS',
      grossAmount: invoice.totalAmount,
      isSimulated: true,
      qrisPayload: _buildSimulatedQrisPayload(
        orderId: orderId,
        amount: invoice.totalAmount,
        unitNumber: invoice.unitNumber,
      ),
      qrisExpiresAt: expiresAt,
      statusMessage: 'QRIS Dinamis dibuat dalam Mode Simulasi (isi Server Key Midtrans di Pengaturan untuk koneksi live).',
    );
  }

  /// Creates an automatic Virtual Account for BCA, Mandiri, BNI, or BRI.
  Future<MidtransChargeResult> createVirtualAccount({
    required Invoice invoice,
    required String bank,
    required AppSettings settings,
  }) async {
    final normalizedBank = bank.trim();
    final orderId = buildOrderId(invoice, normalizedBank.toUpperCase());
    final now = DateTime.now();

    if (settings.hasMidtransCredentials) {
      try {
        final Map<String, dynamic> payload;
        if (normalizedBank.toLowerCase() == 'mandiri') {
          payload = {
            'payment_type': 'echannel',
            'transaction_details': {
              'order_id': orderId,
              'gross_amount': invoice.totalAmount,
            },
            'item_details': _buildItemDetails(invoice),
            'customer_details': _buildCustomerDetails(invoice),
            'echannel': {
              'bill_info1': 'Sewa Unit ${invoice.unitNumber}',
              'bill_info2': 'Periode ${invoice.period}',
            },
          };
        } else {
          payload = {
            'payment_type': 'bank_transfer',
            'transaction_details': {
              'order_id': orderId,
              'gross_amount': invoice.totalAmount,
            },
            'item_details': _buildItemDetails(invoice),
            'customer_details': _buildCustomerDetails(invoice),
            'bank_transfer': {'bank': normalizedBank.toLowerCase()},
          };
        }

        final response = await _apiClient.postJson(
          '${settings.midtransBaseUrl}/v2/charge',
          body: payload,
          headers: {
            'Authorization': ApiClient.basicAuthHeader(
              settings.midtransServerKey.trim(),
            ),
            if (settings.midtransWebhookUrl.trim().isNotEmpty)
              'X-Override-Notification': settings.midtransWebhookUrl.trim(),
          },
        );

        String? vaNumber;
        String? billerCode;
        if (normalizedBank.toLowerCase() == 'mandiri') {
          billerCode = response['biller_code'] as String?;
          final billKey = response['bill_key'] as String?;
          if (billerCode != null && billKey != null) {
            vaNumber = '$billerCode$billKey';
          }
        } else {
          final vaNumbers = response['va_numbers'];
          if (vaNumbers is List && vaNumbers.isNotEmpty) {
            final first = vaNumbers.first;
            if (first is Map && first['va_number'] != null) {
              vaNumber = first['va_number'].toString();
            }
          }
        }

        return MidtransChargeResult(
          orderId: (response['order_id'] as String?) ?? orderId,
          transactionId:
              (response['transaction_id'] as String?) ?? 'MT-$orderId',
          paymentChannel: 'VA $normalizedBank',
          grossAmount: invoice.totalAmount,
          isSimulated: false,
          vaBank: normalizedBank,
          vaNumber:
              vaNumber ??
              _generateSimulatedVaNumber(normalizedBank, invoice.unitNumber),
          billerCode: billerCode,
          statusMessage:
              (response['status_message'] as String?) ??
              'Virtual Account $normalizedBank dibuat melalui Midtrans ${settings.midtransModeLabel}.',
        );
      } on ApiException catch (e) {
        return MidtransChargeResult(
          orderId: orderId,
          transactionId:
              'SIM-VA-${normalizedBank.toUpperCase()}-${now.millisecondsSinceEpoch}',
          paymentChannel: 'VA $normalizedBank',
          grossAmount: invoice.totalAmount,
          isSimulated: true,
          vaBank: normalizedBank,
          vaNumber: _generateSimulatedVaNumber(
            normalizedBank,
            invoice.unitNumber,
          ),
          statusMessage:
              'Fallback simulasi lokal (Midtrans API: ${e.message}).',
        );
      }
    }

    return MidtransChargeResult(
      orderId: orderId,
      transactionId:
          'SIM-VA-${normalizedBank.toUpperCase()}-${now.millisecondsSinceEpoch}',
      paymentChannel: 'VA $normalizedBank',
      grossAmount: invoice.totalAmount,
      isSimulated: true,
      vaBank: normalizedBank,
      vaNumber: _generateSimulatedVaNumber(normalizedBank, invoice.unitNumber),
      statusMessage:
          'Virtual Account $normalizedBank dibuat dalam Mode Simulasi.',
    );
  }

  /// Queries Midtrans `/v2/{order_id}/status` to synchronize payment status.
  Future<MidtransStatusResult> checkTransactionStatus({
    required String orderId,
    required Invoice invoice,
    required AppSettings settings,
  }) async {
    if (settings.hasMidtransCredentials && !orderId.startsWith('SIM-')) {
      final response = await _apiClient.getJson(
        '${settings.midtransBaseUrl}/v2/$orderId/status',
        headers: {
          'Authorization': ApiClient.basicAuthHeader(
            settings.midtransServerKey.trim(),
          ),
        },
      );
      return MidtransStatusResult(
        orderId: (response['order_id'] as String?) ?? orderId,
        transactionId: (response['transaction_id'] as String?) ?? '',
        transactionStatus:
            (response['transaction_status'] as String?) ?? 'pending',
        statusCode: (response['status_code'] as String?) ?? '201',
        grossAmount:
            (response['gross_amount'] as String?) ??
            '${invoice.totalAmount}.00',
        paymentType: (response['payment_type'] as String?) ?? 'qris',
        isSimulated: false,
        settlementTime: response['settlement_time'] != null
            ? DateTime.tryParse(response['settlement_time'] as String)
            : null,
      );
    }

    return MidtransStatusResult(
      orderId: orderId,
      transactionId: invoice.midtransTransactionId ?? 'SIM-$orderId',
      transactionStatus: invoice.isPaid ? 'settlement' : 'pending',
      statusCode: invoice.isPaid ? '200' : '201',
      grossAmount: '${invoice.totalAmount}.00',
      paymentType: (invoice.paymentChannel ?? 'qris').toLowerCase(),
      isSimulated: true,
      settlementTime: invoice.paidAt,
    );
  }

  List<Map<String, dynamic>> _buildItemDetails(Invoice invoice) {
    final items = <Map<String, dynamic>>[
      {
        'id': 'RENT-${invoice.period}',
        'price': invoice.baseRent,
        'quantity': 1,
        'name': 'Sewa Unit ${invoice.unitNumber} (${invoice.period})',
      },
    ];
    if (invoice.lateFee > 0) {
      items.add({
        'id': 'LATE-${invoice.period}',
        'price': invoice.lateFee,
        'quantity': 1,
        'name': 'Denda Keterlambatan',
      });
    }
    return items;
  }

  Map<String, dynamic> _buildCustomerDetails(Invoice invoice) {
    return {
      'first_name': invoice.tenantName.isNotEmpty
          ? invoice.tenantName
          : 'Penyewa ${invoice.unitNumber}',
      'email': invoice.tenantEmail.isNotEmpty
          ? invoice.tenantEmail
          : 'tenant@apartrent.id',
      'phone': invoice.tenantPhone,
    };
  }

  String? _extractQrisString(Map<String, dynamic> response) {
    if (response['qr_string'] is String &&
        (response['qr_string'] as String).isNotEmpty) {
      return response['qr_string'] as String;
    }
    final actions = response['actions'];
    if (actions is List) {
      for (final action in actions) {
        if (action is Map &&
            action['name'] == 'generate-qr-code' &&
            action['url'] is String) {
          return action['url'] as String;
        }
      }
    }
    return null;
  }

  /// Generates an EMVCo-style QRIS payload string for offline preview/testing.
  String _buildSimulatedQrisPayload({
    required String orderId,
    required int amount,
    required String unitNumber,
  }) {
    final amountStr = amount.toString();
    final ref = '$orderId|$unitNumber';
    return '00020101021226610014ID.CO.QRIS.WWW0118936009143APARTRENT0215$orderId'
        '52046513530336054${amountStr.length.toString().padLeft(2, '0')}$amountStr'
        '5802ID5919APARTRENT MANAGEMEN6007JAKARTA62${(ref.length + 4).toString().padLeft(2, '0')}05${ref.length.toString().padLeft(2, '0')}$ref'
        '6304A1B2';
  }

  String _generateSimulatedVaNumber(String bank, String unitNumber) {
    final prefix = switch (bank.toUpperCase()) {
      'BCA' => '39010',
      'MANDIRI' => '70012',
      'BNI' => '88080',
      'BRI' => '26215',
      _ => '90001',
    };
    final digitsOnly = unitNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final unitSegment = digitsOnly
        .padLeft(4, '0')
        .substring(max(0, digitsOnly.padLeft(4, '0').length - 4));
    final randomSuffix = (100000 + Random().nextInt(899999)).toString();
    return '$prefix$unitSegment$randomSuffix';
  }
}
