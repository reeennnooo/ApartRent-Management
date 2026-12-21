import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/rbac_guard.dart';
import '../../../core/services/midtrans_service.dart';
import '../../../core/services/midtrans_webhook_handler.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/invoice.dart';
import '../domain/invoice_repository.dart';

class InvoicesFilterState {
  const InvoicesFilterState({
    this.period,
    this.tower,
    this.status,
    this.searchQuery = '',
    this.page = 1,
  });

  /// Formatted as YYYY-MM. Null means all periods.
  final String? period;
  final String? tower;
  final InvoiceStatus? status;
  final String searchQuery;
  final int page;

  InvoicesFilterState copyWith({
    String? period,
    bool clearPeriod = false,
    String? tower,
    bool clearTower = false,
    InvoiceStatus? status,
    bool clearStatus = false,
    String? searchQuery,
    int? page,
  }) {
    return InvoicesFilterState(
      period: clearPeriod ? null : (period ?? this.period),
      tower: clearTower ? null : (tower ?? this.tower),
      status: clearStatus ? null : (status ?? this.status),
      searchQuery: searchQuery ?? this.searchQuery,
      page: page ?? this.page,
    );
  }
}

class InvoicesViewData {
  const InvoicesViewData({
    required this.pageData,
    required this.towers,
    required this.periods,
  });

  final PaginatedInvoices pageData;
  final List<String> towers;
  final List<String> periods;
}

final invoicesFilterProvider = StateProvider<InvoicesFilterState>(
  (ref) => InvoicesFilterState(period: AppFormatters.currentPeriod()),
);

final invoicesDataProvider = FutureProvider<InvoicesViewData>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  final filter = ref.watch(invoicesFilterProvider);
  final repo = ref.watch(invoiceRepositoryProvider);

  final results = await Future.wait([
    repo.getInvoices(
      period: filter.period,
      tower: filter.tower,
      status: filter.status,
      searchQuery: filter.searchQuery,
      page: filter.page,
      pageSize: AppConstants.invoicePageSize,
    ),
    repo.getDistinctTowers(),
    repo.getDistinctPeriods(),
  ]);

  return InvoicesViewData(
    pageData: results[0] as PaginatedInvoices,
    towers: results[1] as List<String>,
    periods: results[2] as List<String>,
  );
});

class InvoicesActionController {
  InvoicesActionController(this._ref);

  final Ref _ref;

  Future<BulkGenerateResult> generateBulk({
    required String period,
    required DateTime dueDate,
    required bool applyLateFeeIfOverdue,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.generateBulkInvoices);

    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final result = await _ref
        .read(invoiceRepositoryProvider)
        .generateBulkForOccupiedUnits(
          period: period,
          dueDate: dueDate,
          defaultLateFee: settings.defaultLateFee,
          applyLateFeeIfOverdue: applyLateFeeIfOverdue,
        );

    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'GENERATE_BULK_INVOICE',
          entityType: 'invoice',
          entityId: period,
          details:
              'Generate massal periode $period: ${result.createdCount} dibuat, ${result.skippedCount} dilewati (dari ${result.totalOccupiedUnits} unit terisi).',
        );
    notifyDataChanged(_ref);
    return result;
  }

  Future<void> reviseInvoice({
    required Invoice invoice,
    required int baseRent,
    required int lateFee,
    required DateTime dueDate,
    String? notes,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.reviseInvoice);

    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final dueOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final newStatus = invoice.isPaid
        ? InvoiceStatus.paid
        : (dueOnly.isBefore(todayOnly)
              ? InvoiceStatus.overdue
              : InvoiceStatus.pending);

    final updated = invoice.copyWith(
      baseRent: baseRent,
      lateFee: lateFee,
      totalAmount: baseRent + lateFee,
      dueDate: dueOnly,
      status: newStatus,
      notes: notes?.trim(),
      updatedAt: DateTime.now(),
    );

    await _ref.read(invoiceRepositoryProvider).updateInvoice(updated);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'REVISE_INVOICE',
          entityType: 'invoice',
          entityId: invoice.id,
          details:
              'Revisi ${invoice.invoiceNumber} (${invoice.unitNumber}): Sewa ${AppFormatters.rupiah(baseRent)}, Denda ${AppFormatters.rupiah(lateFee)}, Total ${AppFormatters.rupiah(baseRent + lateFee)}.',
        );
    notifyDataChanged(_ref);
  }

  Future<void> deleteInvoice(Invoice invoice) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.deleteInvoice);

    await _ref.read(invoiceRepositoryProvider).deleteInvoice(invoice.id);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'DELETE_INVOICE',
          entityType: 'invoice',
          entityId: invoice.id,
          details:
              'Menghapus tagihan ${invoice.invoiceNumber} (${invoice.unitNumber}, periode ${invoice.period}).',
        );
    notifyDataChanged(_ref);
  }

  Future<({Invoice invoice, MidtransChargeResult charge})> createQris(
    Invoice invoice,
  ) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.showPaymentGateway);

    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final charge = await _ref
        .read(midtransServiceProvider)
        .createQrisCharge(invoice: invoice, settings: settings);

    final updated = await _ref
        .read(invoiceRepositoryProvider)
        .savePaymentInitiation(
          invoiceId: invoice.id,
          orderId: charge.orderId,
          transactionId: charge.transactionId,
          paymentChannel: charge.paymentChannel,
          qrisPayload: charge.qrisPayload,
          qrisExpiresAt: charge.qrisExpiresAt,
        );

    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'CREATE_QRIS',
          entityType: 'payment',
          entityId: invoice.id,
          details:
              'Membuat QRIS Dinamis untuk ${invoice.invoiceNumber} (${charge.orderId}, ${charge.isSimulated ? 'Simulasi' : settings.midtransModeLabel}).',
        );
    notifyDataChanged(_ref);
    return (invoice: updated, charge: charge);
  }

  Future<({Invoice invoice, MidtransChargeResult charge})> createVirtualAccount(
    Invoice invoice,
    String bank,
  ) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.showPaymentGateway);

    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final charge = await _ref
        .read(midtransServiceProvider)
        .createVirtualAccount(invoice: invoice, bank: bank, settings: settings);

    final updated = await _ref
        .read(invoiceRepositoryProvider)
        .savePaymentInitiation(
          invoiceId: invoice.id,
          orderId: charge.orderId,
          transactionId: charge.transactionId,
          paymentChannel: charge.paymentChannel,
          vaBank: charge.vaBank,
          vaNumber: charge.vaNumber,
        );

    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'CREATE_VA',
          entityType: 'payment',
          entityId: invoice.id,
          details:
              'Membuat Virtual Account $bank (${charge.vaNumber}) untuk ${invoice.invoiceNumber}.',
        );
    notifyDataChanged(_ref);
    return (invoice: updated, charge: charge);
  }

  /// Processes a real or simulated Midtrans webhook notification end-to-end.
  Future<({Invoice invoice, WebhookVerificationResult verification})>
  processWebhookSettlement({
    required Invoice invoice,
    required String paymentChannel,
    Map<String, dynamic>? customWebhookPayload,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.showPaymentGateway);

    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final handler = _ref.read(midtransWebhookHandlerProvider);

    final payload =
        customWebhookPayload ??
        handler.buildSimulatedSettlementPayload(
          invoice: invoice,
          settings: settings,
          paymentChannel: paymentChannel,
        );

    final verification = handler.parseAndVerify(
      payload: payload,
      settings: settings,
    );

    if (!verification.isSignatureValid) {
      throw Exception('Signature key webhook Midtrans tidak valid (SHA-512).');
    }
    if (!verification.isSettled) {
      throw Exception(
        'Status transaksi Midtrans belum lunas (${verification.transactionStatus}).',
      );
    }

    final paidInvoice = await _ref
        .read(invoiceRepositoryProvider)
        .markAsPaid(
          invoiceId: invoice.id,
          midtransOrderId: verification.orderId,
          midtransTransactionId: verification.transactionId,
          paymentChannel: verification.paymentChannel,
          paidAt: verification.settlementTime,
        );

    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'WEBHOOK_SETTLEMENT',
          entityType: 'payment',
          entityId: invoice.id,
          details:
              'Pelunasan ${invoice.invoiceNumber} via ${verification.paymentChannel} (Kuitansi ${paidInvoice.receiptNumber}, TxID ${verification.transactionId}).',
        );
    notifyDataChanged(_ref);
    return (invoice: paidInvoice, verification: verification);
  }

  Future<({MidtransStatusResult status, Invoice? updatedInvoice})>
  checkMidtransStatus(Invoice invoice) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.showPaymentGateway);

    final orderId = invoice.midtransOrderId;
    if (orderId == null || orderId.isEmpty) {
      throw Exception(
        'Belum ada Order ID Midtrans. Buat QRIS atau Virtual Account terlebih dahulu.',
      );
    }

    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final status = await _ref
        .read(midtransServiceProvider)
        .checkTransactionStatus(
          orderId: orderId,
          invoice: invoice,
          settings: settings,
        );

    Invoice? updatedInvoice;
    if (status.isSettled && !invoice.isPaid) {
      updatedInvoice = await _ref
          .read(invoiceRepositoryProvider)
          .markAsPaid(
            invoiceId: invoice.id,
            midtransOrderId: status.orderId,
            midtransTransactionId: status.transactionId.isNotEmpty
                ? status.transactionId
                : (invoice.midtransTransactionId ?? 'MT-$orderId'),
            paymentChannel: invoice.paymentChannel ?? 'QRIS',
            paidAt: status.settlementTime ?? DateTime.now(),
          );
      await _ref
          .read(auditLogRepositoryProvider)
          .record(
            actor: actor!,
            action: 'SYNC_MIDTRANS_PAID',
            entityType: 'payment',
            entityId: invoice.id,
            details:
                'Sinkronisasi status Midtrans LUNAS untuk ${invoice.invoiceNumber} (Order $orderId).',
          );
      notifyDataChanged(_ref);
    }

    return (status: status, updatedInvoice: updatedInvoice);
  }

  Future<NotificationResult> sendInvoiceWhatsApp(
    Invoice invoice, {
    String? customMessage,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.sendInvoice);

    final result = await _ref
        .read(notificationServiceProvider)
        .sendViaWhatsApp(invoice, customMessage: customMessage);

    if (result.success) {
      await _ref
          .read(invoiceRepositoryProvider)
          .recordNotificationSent(
            invoiceId: invoice.id,
            channel: 'WhatsApp',
            sentAt: DateTime.now(),
          );
      await _ref
          .read(auditLogRepositoryProvider)
          .record(
            actor: actor!,
            action: 'SEND_INVOICE_WA',
            entityType: 'invoice',
            entityId: invoice.id,
            details:
                'Mengirim tagihan ${invoice.invoiceNumber} ke WhatsApp ${invoice.tenantPhone}.',
          );
      notifyDataChanged(_ref);
    }
    return result;
  }

  Future<NotificationResult> sendInvoiceEmail(
    Invoice invoice, {
    String? customMessage,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.sendInvoice);

    final result = await _ref
        .read(notificationServiceProvider)
        .sendViaEmail(invoice, customMessage: customMessage);

    if (result.success) {
      await _ref
          .read(invoiceRepositoryProvider)
          .recordNotificationSent(
            invoiceId: invoice.id,
            channel: 'Email',
            sentAt: DateTime.now(),
          );
      await _ref
          .read(auditLogRepositoryProvider)
          .record(
            actor: actor!,
            action: 'SEND_INVOICE_EMAIL',
            entityType: 'invoice',
            entityId: invoice.id,
            details:
                'Mengirim tagihan ${invoice.invoiceNumber} ke Email ${invoice.tenantEmail}.',
          );
      notifyDataChanged(_ref);
    }
    return result;
  }
}

final invoicesActionControllerProvider = Provider<InvoicesActionController>(
  (ref) => InvoicesActionController(ref),
);
