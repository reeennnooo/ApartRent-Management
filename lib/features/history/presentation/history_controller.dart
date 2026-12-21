import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/rbac_guard.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../invoices/domain/invoice.dart';

class HistoryFilterState {
  const HistoryFilterState({this.period, this.searchQuery = ''});

  final String? period;
  final String searchQuery;

  HistoryFilterState copyWith({
    String? period,
    bool clearPeriod = false,
    String? searchQuery,
  }) {
    return HistoryFilterState(
      period: clearPeriod ? null : (period ?? this.period),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

final historyFilterProvider = StateProvider<HistoryFilterState>(
  (ref) => const HistoryFilterState(),
);

final paidHistoryProvider = FutureProvider<List<Invoice>>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  final filter = ref.watch(historyFilterProvider);
  return ref
      .watch(invoiceRepositoryProvider)
      .getPaidInvoices(period: filter.period, searchQuery: filter.searchQuery);
});

final historyPeriodsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  return ref.watch(invoiceRepositoryProvider).getDistinctPeriods();
});

class HistoryActionController {
  HistoryActionController(this._ref);

  final Ref _ref;

  Future<void> printPdfReceipt(Invoice invoice) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.exportReceiptAndCsv);

    await _ref.read(pdfReceiptServiceProvider).printReceipt(invoice);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'PRINT_PDF_RECEIPT',
          entityType: 'receipt',
          entityId: invoice.id,
          details:
              'Mencetak kuitansi PDF ${invoice.receiptNumber ?? invoice.invoiceNumber} (Unit ${invoice.unitNumber}).',
        );
    notifyDataChanged(_ref);
  }

  Future<void> sharePdfReceipt(Invoice invoice) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.exportReceiptAndCsv);

    await _ref.read(pdfReceiptServiceProvider).shareReceipt(invoice);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'SHARE_PDF_RECEIPT',
          entityType: 'receipt',
          entityId: invoice.id,
          details:
              'Menyimpan/membagikan kuitansi PDF ${invoice.receiptNumber ?? invoice.invoiceNumber}.',
        );
    notifyDataChanged(_ref);
  }

  Future<String> exportCsv(
    List<Invoice> paidInvoices, {
    String? periodLabel,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.exportReceiptAndCsv);

    final path = await _ref
        .read(csvExportServiceProvider)
        .exportAndShare(paidInvoices, periodLabel: periodLabel);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'EXPORT_CSV',
          entityType: 'reconciliation',
          entityId: periodLabel ?? 'all',
          details:
              'Ekspor laporan rekonsiliasi CSV (${paidInvoices.length} transaksi lunas).',
        );
    notifyDataChanged(_ref);
    return path;
  }
}

final historyActionControllerProvider = Provider<HistoryActionController>(
  (ref) => HistoryActionController(ref),
);
