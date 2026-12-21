import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../invoices/domain/invoice.dart';
import '../../invoices/presentation/invoice_payment_sheet.dart';
import '../../invoices/presentation/invoice_send_sheet.dart';
import '../domain/dashboard_summary.dart';
import 'dashboard_controller.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  void _shiftPeriod(WidgetRef ref, int delta) {
    final current = ref.read(dashboardPeriodProvider);
    final parts = current.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final next = DateTime(year, month + delta, 1);
    ref.read(dashboardPeriodProvider.notifier).state =
        AppFormatters.periodFromDate(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(dashboardPeriodProvider);
    final summaryAsync = ref.watch(dashboardSummaryProvider);

    return Scaffold(
      backgroundColor: AppConstants.softBackground,
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Gagal memuat dasbor: $err'),
          ),
        ),
        data: (summary) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(dashboardSummaryProvider);
              await ref.read(dashboardSummaryProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                // Period Header Bar
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          color: AppConstants.navyPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Periode:',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppConstants.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shiftPeriod(ref, -1),
                        ),
                        Column(
                          children: [
                            Text(
                              AppFormatters.periodLabel(period),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppConstants.navyHeader,
                              ),
                            ),
                            Text(
                              period,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppConstants.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => _shiftPeriod(ref, 1),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 4 KPI Cards (2x2 Grid)
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.32,
                  children: [
                    _KpiCard(
                      title: 'Okupansi Unit',
                      value:
                          '${summary.unitCounts.occupied} / ${summary.unitCounts.total}',
                      subtitle:
                          '${summary.unitCounts.occupancyRate.toStringAsFixed(0)}% terisi • ${summary.unitCounts.vacant} kosong',
                      icon: Icons.apartment_rounded,
                      accentColor: AppConstants.navyPrimary,
                    ),
                    _KpiCard(
                      title: 'Total Tagihan',
                      value: AppFormatters.compactRupiah(
                        summary.totalBilledAmount,
                      ),
                      subtitle:
                          '${summary.totalBilledCount} tagihan • ${AppFormatters.rupiah(summary.totalBilledAmount)}',
                      icon: Icons.receipt_long_rounded,
                      accentColor: AppConstants.navyHeader,
                    ),
                    _KpiCard(
                      title: 'Total Lunas',
                      value: AppFormatters.compactRupiah(
                        summary.totalPaidAmount,
                      ),
                      subtitle:
                          '${summary.collectionRate.toStringAsFixed(1)}% koleksi (${summary.totalPaidCount} lunas)',
                      icon: Icons.check_circle_rounded,
                      accentColor: AppConstants.statusPaid,
                    ),
                    _KpiCard(
                      title: 'Belum Terbayar',
                      value: AppFormatters.compactRupiah(summary.unpaidAmount),
                      subtitle:
                          '${summary.pendingCount} menunggu • ${summary.overdueCount} terlambat',
                      icon: Icons.pending_actions_rounded,
                      accentColor: summary.overdueCount > 0
                          ? AppConstants.statusOverdue
                          : AppConstants.statusPending,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Monthly Revenue Bar Chart
                _MonthlyRevenueCard(points: summary.monthlyRevenue),
                const SizedBox(height: 14),

                // QRIS vs Virtual Account Donut Chart
                _PaymentChannelCard(breakdown: summary.channelBreakdown),
                const SizedBox(height: 14),

                // Upcoming Due Invoices
                _UpcomingDueSection(
                  invoices: summary.upcomingDueInvoices,
                  onTapPay: (invoice) {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => InvoicePaymentSheet(invoice: invoice),
                    );
                  },
                  onTapSend: (invoice) {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => InvoiceSendSheet(invoice: invoice),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 17, color: accentColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppConstants.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: accentColor,
                letterSpacing: -0.3,
              ),
            ),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: AppConstants.textSecondary,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyRevenueCard extends StatelessWidget {
  const _MonthlyRevenueCard({required this.points});

  final List<MonthlyRevenuePoint> points;

  @override
  Widget build(BuildContext context) {
    final maxAmount = points.fold<int>(
      0,
      (prev, item) => item.paidAmount > prev ? item.paidAmount : prev,
    );
    final hasData = maxAmount > 0;
    final maxY = hasData ? (maxAmount * 1.25).toDouble() : 1000000.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  color: AppConstants.navyPrimary,
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Grafik Pemasukan Bulanan (6 Bulan Terakhir)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyHeader,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Total pemasukan sewa berstatus Lunas per periode.',
              style: TextStyle(
                fontSize: 11.5,
                color: AppConstants.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 190,
              child: !hasData
                  ? Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppConstants.softBackground,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.show_chart_rounded,
                            size: 36,
                            color: AppConstants.textSecondary,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Belum ada pemasukan lunas tercatat',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppConstants.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : BarChart(
                      BarChartData(
                        maxY: maxY,
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: maxY / 4,
                          getDrawingHorizontalLine: (_) => const FlLine(
                            color: AppConstants.dividerColor,
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 54,
                              getTitlesWidget: (value, meta) {
                                if (value == 0) {
                                  return const Text(
                                    '0',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: AppConstants.textSecondary,
                                    ),
                                  );
                                }
                                return Text(
                                  AppFormatters.compactRupiah(value)
                                      .replaceFirst('Rp ', ''),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppConstants.textSecondary,
                                  ),
                                );
                              },
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              getTitlesWidget: (value, meta) {
                                final idx = value.toInt();
                                if (idx < 0 || idx >= points.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    AppFormatters.periodShortLabel(
                                      points[idx].period,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppConstants.textSecondary,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: List.generate(points.length, (i) {
                          final pt = points[i];
                          return BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: pt.paidAmount.toDouble(),
                                width: 20,
                                color: i == points.length - 1
                                    ? AppConstants.navyPrimary
                                    : AppConstants.navyPrimary.withValues(
                                        alpha: 0.55,
                                      ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentChannelCard extends StatelessWidget {
  const _PaymentChannelCard({required this.breakdown});

  final PaymentChannelBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final hasData = breakdown.totalTransactions > 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.pie_chart_outline_rounded,
                  color: AppConstants.navyPrimary,
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Proporsi Kanal Pembayaran (QRIS vs VA)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyHeader,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (!hasData)
              Container(
                height: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppConstants.softBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Belum ada transaksi lunas pada periode ini.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppConstants.textSecondary,
                  ),
                ),
              )
            else
              Row(
                children: [
                  SizedBox(
                    width: 130,
                    height: 130,
                    child: PieChart(
                      PieChartData(
                        centerSpaceRadius: 34,
                        sectionsSpace: 2,
                        sections: [
                          if (breakdown.qrisCount > 0)
                            PieChartSectionData(
                              value: breakdown.qrisCount.toDouble(),
                              color: AppConstants.navyPrimary,
                              radius: 26,
                              title:
                                  '${breakdown.qrisPercentage.toStringAsFixed(0)}%',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          if (breakdown.vaCount > 0)
                            PieChartSectionData(
                              value: breakdown.vaCount.toDouble(),
                              color: AppConstants.statusPaid,
                              radius: 26,
                              title:
                                  '${breakdown.vaPercentage.toStringAsFixed(0)}%',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ChannelLegendRow(
                          color: AppConstants.navyPrimary,
                          label: 'QRIS Dinamis',
                          count: breakdown.qrisCount,
                          amount: breakdown.qrisAmount,
                          percentage: breakdown.qrisPercentage,
                        ),
                        const SizedBox(height: 10),
                        _ChannelLegendRow(
                          color: AppConstants.statusPaid,
                          label: 'Virtual Account',
                          count: breakdown.vaCount,
                          amount: breakdown.vaAmount,
                          percentage: breakdown.vaPercentage,
                        ),
                        if (breakdown.vaByBankCounts.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: breakdown.vaByBankCounts.entries
                                .map(
                                  (e) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppConstants.softBackground,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${e.key}: ${e.value}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppConstants.textSecondary,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ChannelLegendRow extends StatelessWidget {
  const _ChannelLegendRow({
    required this.color,
    required this.label,
    required this.count,
    required this.amount,
    required this.percentage,
  });

  final Color color;
  final String label;
  final int count;
  final int amount;
  final double percentage;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.only(top: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$label (${percentage.toStringAsFixed(0)}%)',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppConstants.textPrimary,
                ),
              ),
              Text(
                '$count transaksi • ${AppFormatters.rupiah(amount)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppConstants.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UpcomingDueSection extends StatelessWidget {
  const _UpcomingDueSection({
    required this.invoices,
    required this.onTapPay,
    required this.onTapSend,
  });

  final List<Invoice> invoices;
  final ValueChanged<Invoice> onTapPay;
  final ValueChanged<Invoice> onTapSend;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.event_note_rounded,
                  color: AppConstants.navyPrimary,
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tagihan Jatuh Tempo Terdekat',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyHeader,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (invoices.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppConstants.softBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Tidak ada tagihan jatuh tempo saat ini. Semua bersih!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppConstants.textSecondary,
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: invoices.length,
                separatorBuilder: (_, _) => const Divider(height: 16),
                itemBuilder: (context, index) {
                  final inv = invoices[index];
                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Unit ${inv.unitNumber}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppConstants.navyHeader,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge.fromInvoiceStatus(
                                  inv.effectiveStatus,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${inv.tenantName.isNotEmpty ? inv.tenantName : inv.tower} • Tempo ${AppFormatters.date(inv.dueDate)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppConstants.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              AppFormatters.rupiah(inv.totalAmount),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppConstants.navyPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Kirim WA/Email',
                        onPressed: () => onTapSend(inv),
                        icon: const Icon(
                          Icons.send_rounded,
                          size: 19,
                          color: AppConstants.navyPrimary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'QRIS / VA',
                        onPressed: () => onTapPay(inv),
                        icon: const Icon(
                          Icons.qr_code_2_rounded,
                          size: 21,
                          color: AppConstants.navyHeader,
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
