import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../features/invoices/domain/invoice.dart';
import '../../features/settings/domain/app_settings.dart';

class WebhookVerificationResult {
  const WebhookVerificationResult({
    required this.isSignatureValid,
    required this.isSettled,
    required this.orderId,
    required this.transactionId,
    required this.transactionStatus,
    required this.paymentChannel,
    required this.grossAmount,
    required this.settlementTime,
    required this.rawPayload,
  });

  final bool isSignatureValid;
  final bool isSettled;
  final String orderId;
  final String transactionId;
  final String transactionStatus;
  final String paymentChannel;
  final int grossAmount;
  final DateTime settlementTime;
  final Map<String, dynamic> rawPayload;
}

/// Handles Midtrans HTTP notification (webhook) payload verification and
/// settlement parsing, including SHA-512 signature validation.
class MidtransWebhookHandler {
  const MidtransWebhookHandler();

  static const String _simulationFallbackKey = 'APARTRENT-LOCAL-SANDBOX-KEY';

  /// Midtrans signature formula:
  /// `SHA512(order_id + status_code + gross_amount + server_key)`
  String computeSignature({
    required String orderId,
    required String statusCode,
    required String grossAmount,
    required String serverKey,
  }) {
    final keyToUse = serverKey.trim().isNotEmpty
        ? serverKey.trim()
        : _simulationFallbackKey;
    final raw = '$orderId$statusCode$grossAmount$keyToUse';
    return sha512.convert(utf8.encode(raw)).toString();
  }

  /// Builds a realistic Midtrans settlement webhook JSON payload for local
  /// end-to-end verification and testing.
  Map<String, dynamic> buildSimulatedSettlementPayload({
    required Invoice invoice,
    required AppSettings settings,
    required String paymentChannel,
    String? orderId,
    String? transactionId,
  }) {
    final now = DateTime.now();
    final effectiveOrderId =
        orderId ??
        invoice.midtransOrderId ??
        'AR-${invoice.period.replaceAll('-', '')}-${invoice.unitNumber}-${now.millisecondsSinceEpoch % 100000}';
    final effectiveTxId =
        transactionId ??
        invoice.midtransTransactionId ??
        'MT-${now.millisecondsSinceEpoch}';
    const statusCode = '200';
    final grossAmount = '${invoice.totalAmount}.00';
    final signature = computeSignature(
      orderId: effectiveOrderId,
      statusCode: statusCode,
      grossAmount: grossAmount,
      serverKey: settings.midtransServerKey,
    );

    final isQris = paymentChannel.toUpperCase() == 'QRIS';
    final bankName = paymentChannel
        .toUpperCase()
        .replaceFirst('VA ', '')
        .trim();

    return {
      'transaction_time': now.toIso8601String(),
      'settlement_time': now.toIso8601String(),
      'transaction_status': 'settlement',
      'transaction_id': effectiveTxId,
      'status_message': 'midtrans payment notification',
      'status_code': statusCode,
      'signature_key': signature,
      'payment_type': isQris
          ? 'qris'
          : (bankName == 'MANDIRI' ? 'echannel' : 'bank_transfer'),
      'order_id': effectiveOrderId,
      'merchant_id': 'G-APARTRENT',
      'gross_amount': grossAmount,
      'fraud_status': 'accept',
      'currency': 'IDR',
      'apartrent_channel_label': paymentChannel,
      if (!isQris && bankName != 'MANDIRI')
        'va_numbers': [
          {
            'bank': bankName.toLowerCase(),
            'va_number': invoice.vaNumber ?? '000000000000',
          },
        ],
    };
  }

  /// Verifies a Midtrans webhook JSON payload and extracts normalized status.
  WebhookVerificationResult parseAndVerify({
    required Map<String, dynamic> payload,
    required AppSettings settings,
  }) {
    final orderId = (payload['order_id'] ?? '').toString();
    final statusCode = (payload['status_code'] ?? '').toString();
    final grossAmountStr = (payload['gross_amount'] ?? '0.00').toString();
    final providedSignature = (payload['signature_key'] ?? '').toString();
    final transactionStatus = (payload['transaction_status'] ?? 'pending')
        .toString()
        .toLowerCase();
    final fraudStatus = (payload['fraud_status'] ?? 'accept')
        .toString()
        .toLowerCase();
    final transactionId = (payload['transaction_id'] ?? 'MT-$orderId')
        .toString();

    final expectedSignature = computeSignature(
      orderId: orderId,
      statusCode: statusCode,
      grossAmount: grossAmountStr,
      serverKey: settings.midtransServerKey,
    );

    final isSignatureValid =
        providedSignature.isNotEmpty &&
        providedSignature.toLowerCase() == expectedSignature.toLowerCase();

    final isSettled =
        transactionStatus == 'settlement' ||
        (transactionStatus == 'capture' && fraudStatus == 'accept');

    final settlementTime =
        DateTime.tryParse((payload['settlement_time'] ?? '').toString()) ??
        DateTime.tryParse((payload['transaction_time'] ?? '').toString()) ??
        DateTime.now();

    final parsedAmount = double.tryParse(grossAmountStr)?.round() ?? 0;

    final channel = _resolvePaymentChannel(payload);

    return WebhookVerificationResult(
      isSignatureValid: isSignatureValid,
      isSettled: isSettled,
      orderId: orderId,
      transactionId: transactionId,
      transactionStatus: transactionStatus,
      paymentChannel: channel,
      grossAmount: parsedAmount,
      settlementTime: settlementTime,
      rawPayload: payload,
    );
  }

  String _resolvePaymentChannel(Map<String, dynamic> payload) {
    final explicit = payload['apartrent_channel_label'] as String?;
    if (explicit != null && explicit.isNotEmpty) return explicit;

    final paymentType = (payload['payment_type'] ?? '')
        .toString()
        .toLowerCase();
    if (paymentType == 'qris' || paymentType == 'gopay') {
      return 'QRIS';
    }
    if (paymentType == 'echannel') {
      return 'VA Mandiri';
    }
    if (paymentType == 'bank_transfer') {
      final vaNumbers = payload['va_numbers'];
      if (vaNumbers is List && vaNumbers.isNotEmpty) {
        final first = vaNumbers.first;
        if (first is Map && first['bank'] != null) {
          final bank = first['bank'].toString().toUpperCase();
          return 'VA $bank';
        }
      }
      if (payload['permata_va_number'] != null) return 'VA Permata';
    }
    return 'QRIS';
  }
}
