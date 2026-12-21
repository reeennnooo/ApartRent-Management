import '../../dashboard/domain/dashboard_summary.dart';
import 'invoice.dart';

class BulkGenerateResult {
  const BulkGenerateResult({
    required this.createdCount,
    required this.skippedCount,
    required this.totalOccupiedUnits,
    required this.period,
  });

  final int createdCount;
  final int skippedCount;
  final int totalOccupiedUnits;
  final String period;
}

abstract class InvoiceRepository {
  Future<void> syncOverdueStatuses();

  Future<PaginatedInvoices> getInvoices({
    String? period,
    String? tower,
    InvoiceStatus? status,
    String? searchQuery,
    int page = 1,
    int pageSize = 25,
  });

  Future<List<Invoice>> getPaidInvoices({String? period, String? searchQuery});

  Future<List<String>> getDistinctPeriods();
  Future<List<String>> getDistinctTowers();
  Future<Invoice?> getById(String id);

  Future<BulkGenerateResult> generateBulkForOccupiedUnits({
    required String period,
    required DateTime dueDate,
    int defaultLateFee = 0,
    bool applyLateFeeIfOverdue = false,
  });

  Future<void> updateInvoice(Invoice invoice);

  Future<Invoice> savePaymentInitiation({
    required String invoiceId,
    required String orderId,
    required String transactionId,
    required String paymentChannel,
    String? vaBank,
    String? vaNumber,
    String? qrisPayload,
    DateTime? qrisExpiresAt,
  });

  Future<Invoice> markAsPaid({
    required String invoiceId,
    required String midtransOrderId,
    required String midtransTransactionId,
    required String paymentChannel,
    required DateTime paidAt,
  });

  Future<void> recordNotificationSent({
    required String invoiceId,
    required String channel,
    required DateTime sentAt,
  });

  Future<void> deleteInvoice(String id);

  Future<DashboardSummary> getDashboardSummary(String period);
}
