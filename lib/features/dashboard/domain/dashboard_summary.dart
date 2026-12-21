import '../../invoices/domain/invoice.dart';
import '../../units/domain/unit_repository.dart';

class MonthlyRevenuePoint {
  const MonthlyRevenuePoint({
    required this.period,
    required this.paidAmount,
    required this.billedAmount,
  });

  final String period;
  final int paidAmount;
  final int billedAmount;
}

class PaymentChannelBreakdown {
  const PaymentChannelBreakdown({
    required this.qrisCount,
    required this.qrisAmount,
    required this.vaCount,
    required this.vaAmount,
    required this.vaByBankCounts,
  });

  final int qrisCount;
  final int qrisAmount;
  final int vaCount;
  final int vaAmount;
  final Map<String, int> vaByBankCounts;

  int get totalTransactions => qrisCount + vaCount;
  int get totalAmount => qrisAmount + vaAmount;

  double get qrisPercentage =>
      totalTransactions == 0 ? 0 : (qrisCount / totalTransactions) * 100;
  double get vaPercentage =>
      totalTransactions == 0 ? 0 : (vaCount / totalTransactions) * 100;
}

class DashboardSummary {
  const DashboardSummary({
    required this.period,
    required this.unitCounts,
    required this.totalBilledAmount,
    required this.totalBilledCount,
    required this.totalPaidAmount,
    required this.totalPaidCount,
    required this.unpaidAmount,
    required this.pendingCount,
    required this.overdueCount,
    required this.monthlyRevenue,
    required this.channelBreakdown,
    required this.upcomingDueInvoices,
  });

  final String period;
  final UnitSummaryCounts unitCounts;
  final int totalBilledAmount;
  final int totalBilledCount;
  final int totalPaidAmount;
  final int totalPaidCount;
  final int unpaidAmount;
  final int pendingCount;
  final int overdueCount;
  final List<MonthlyRevenuePoint> monthlyRevenue;
  final PaymentChannelBreakdown channelBreakdown;
  final List<Invoice> upcomingDueInvoices;

  double get collectionRate =>
      totalBilledAmount == 0 ? 0 : (totalPaidAmount / totalBilledAmount) * 100;

  int get unpaidCount => pendingCount + overdueCount;
}
