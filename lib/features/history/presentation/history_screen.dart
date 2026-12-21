import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../../invoices/domain/invoice.dart';
import 'history_controller.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchController = TextEditingController();
  bool _isExporting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _exportCsv(List<Invoice> items, String? period) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada transaksi lunas untuk diekspor ke CSV.'),
        ),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      await ref
          .read(historyActionControllerProvider)
          .exportCsv(items, periodLabel: period);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Laporan CSV (${items.length} transaksi) siap dibagikan/disimpan.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal ekspor CSV: $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(historyFilterProvider);
    final paidAsync = ref.watch(paidHistoryProvider);
    final periodsAsync = ref.watch(historyPeriodsProvider);

    return Scaffold(
      backgroundColor: AppConstants.softBackground,
      body: paidAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) =>
            Center(child: Text('Gagal memuat riwayat rekonsiliasi: $err')),
        data: (paidInvoices) {
          final totalCollected = paidInvoices.fold<int>(
            0,
            (sum, inv) => sum + inv.totalAmount,
          );

          return Column(
            children: [
              // Filter & CSV Export Header
              Container(
                color: AppConstants.surfaceWhite,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppConstants.softBackground,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppConstants.borderColor,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${paidInvoices.length} Transaksi Lunas',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppConstants.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppFormatters.rupiah(totalCollected),
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppConstants.statusPaid,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: _isExporting
                              ? null
                              : () => _exportCsv(paidInvoices, filter.period),
                          icon: _isExporting
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Ekspor CSV'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: 'Cari No. Kuitansi, ID Midtrans, Unit, Penyewa...',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: filter.searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.clear_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        ref
                                            .read(
                                              historyFilterProvider.notifier,
                                            )
                                            .state = filter.copyWith(
                                          searchQuery: '',
                                        );
                                      },
                                    )
                                  : null,
                            ),
                            onChanged: (val) {
                              ref.read(historyFilterProvider.notifier).state =
                                  filter.copyWith(searchQuery: val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        periodsAsync.maybeWhen(
                          data: (periods) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: AppConstants.softBackground,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppConstants.borderColor,
                              ),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String?>(
                                value: periods.contains(filter.period)
                                    ? filter.period
                                    : null,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppConstants.textPrimary,
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('Semua'),
                                  ),
                                  ...periods.map(
                                    (p) => DropdownMenuItem<String?>(
                                      value: p,
                                      child: Text(p),
                                    ),
                                  ),
                                ],
                                onChanged: (val) {
                                  ref
                                      .read(historyFilterProvider.notifier)
                                      .state = filter.copyWith(
                                    period: val,
                                    clearPeriod: val == null,
                                  );
                                },
                              ),
                            ),
                          ),
                          orElse: () => const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              Expanded(
                child: paidInvoices.isEmpty
                    ? const EmptyStateWidget(
                        icon: Icons.history_rounded,
                        title: 'Belum Ada Riwayat Lunas',
                        description: 'Transaksi yang telah berstatus Lunas via QRIS atau Virtual Account Midtrans akan muncul di sini lengkap dengan No. Kuitansi PDF dan ekspor CSV.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: paidInvoices.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final inv = paidInvoices[index];
                          return _ReconciliationCard(
                            invoice: inv,
                            onPrintPdf: () async {
                              try {
                                await ref
                                    .read(historyActionControllerProvider)
                                    .printPdfReceipt(inv);
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Gagal cetak PDF: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                            onSharePdf: () async {
                              try {
                                await ref
                                    .read(historyActionControllerProvider)
                                    .sharePdfReceipt(inv);
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Gagal simpan PDF: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReconciliationCard extends StatelessWidget {
  const _ReconciliationCard({
    required this.invoice,
    required this.onPrintPdf,
    required this.onSharePdf,
  });

  final Invoice invoice;
  final VoidCallback onPrintPdf;
  final VoidCallback onSharePdf;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        invoice.receiptNumber ?? 'KWT-${invoice.invoiceNumber}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppConstants.navyHeader,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Unit ${invoice.unitNumber} (${invoice.tower}) • ${invoice.tenantName}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge.fromInvoiceStatus(InvoiceStatus.paid),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppConstants.softBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  _DetailRow(
                    label: 'ID Transaksi Midtrans',
                    value: invoice.midtransTransactionId ?? '-',
                  ),
                  const SizedBox(height: 4),
                  _DetailRow(
                    label: 'Kanal Bayar',
                    value: invoice.paymentChannel ?? '-',
                  ),
                  const SizedBox(height: 4),
                  _DetailRow(
                    label: 'Waktu Lunas',
                    value: invoice.paidAt != null
                        ? AppFormatters.dateTime(invoice.paidAt!)
                        : '-',
                  ),
                  const SizedBox(height: 4),
                  _DetailRow(
                    label: 'Periode Sewa',
                    value: AppFormatters.periodLabel(invoice.period),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Divider(height: 1),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Diterima',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        AppFormatters.rupiah(invoice.totalAmount),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppConstants.statusPaid,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPrintPdf,
                    icon: const Icon(Icons.print_outlined, size: 17),
                    label: const Text('Cetak Kuitansi PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onSharePdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                    label: const Text('Simpan / Bagikan'),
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 145,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppConstants.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppConstants.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
