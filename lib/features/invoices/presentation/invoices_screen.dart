import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/rbac_guard.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/invoice.dart';
import '../domain/invoice_repository.dart';
import 'auto_wa_reminder_controller.dart';
import 'bulk_generate_dialog.dart';
import 'invoice_payment_sheet.dart';
import 'invoice_revise_dialog.dart';
import 'invoice_send_sheet.dart';
import 'invoices_controller.dart';
import 'wa_h2_queue_sheet.dart';

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _shiftFilterPeriod(int delta) {
    final filter = ref.read(invoicesFilterProvider);
    final base = filter.period ?? AppFormatters.currentPeriod();
    final parts = base.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final next = DateTime(year, month + delta, 1);
    ref.read(invoicesFilterProvider.notifier).state = filter.copyWith(
      period: AppFormatters.periodFromDate(next),
      page: 1,
    );
  }

  Future<void> _openBulkGenerate() async {
    final filter = ref.read(invoicesFilterProvider);
    final initialPeriod = filter.period ?? AppFormatters.currentPeriod();
    final result = await showDialog<BulkGenerateResult>(
      context: context,
      builder: (_) => BulkGenerateDialog(initialPeriod: initialPeriod),
    );
    if (result == null || !mounted) return;

    ref.read(invoicesFilterProvider.notifier).state = filter.copyWith(
      period: result.period,
      page: 1,
    );

    final msg = result.totalOccupiedUnits == 0
        ? 'Belum ada unit berstatus Terisi di Master Unit.'
        : 'Generate selesai (${result.period}): ${result.createdCount} tagihan baru dibuat, ${result.skippedCount} sudah ada.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openWaH2Queue() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const WaH2ReminderQueueSheet(),
    );
  }

  Future<void> _openSendSheet(Invoice invoice) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InvoiceSendSheet(invoice: invoice),
    );
  }

  Future<void> _openPaymentSheet(Invoice invoice) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InvoicePaymentSheet(invoice: invoice),
    );
  }

  Future<void> _openReviseDialog(Invoice invoice) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => InvoiceReviseDialog(invoice: invoice),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tagihan ${invoice.invoiceNumber} berhasil direvisi.'),
        ),
      );
    }
  }

  Future<void> _confirmDelete(Invoice invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Tagihan?'),
        content: Text(
          'Tagihan ${invoice.invoiceNumber} (Unit ${invoice.unitNumber}, ${AppFormatters.periodLabel(invoice.period)}) akan dihapus permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppConstants.statusOverdue,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(invoicesActionControllerProvider).deleteInvoice(invoice);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tagihan ${invoice.invoiceNumber} dihapus.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canRevise = RbacGuard.canUser(user, AppPermission.reviseInvoice);
    final canDelete = RbacGuard.canUser(user, AppPermission.deleteInvoice);
    final filter = ref.watch(invoicesFilterProvider);
    final invoicesAsync = ref.watch(invoicesDataProvider);
    final pendingWaCount = ref.watch(autoWaPendingCountProvider);

    return Scaffold(
      backgroundColor: AppConstants.softBackground,
      body: Column(
        children: [
          // Top Action + Filter Panel
          Container(
            color: AppConstants.surfaceWhite,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // Period Selector (YYYY-MM)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppConstants.softBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppConstants.borderColor),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.chevron_left_rounded),
                              onPressed: () => _shiftFilterPeriod(-1),
                            ),
                            InkWell(
                              onTap: () {
                                // Toggle between current period and all periods
                                ref
                                    .read(invoicesFilterProvider.notifier)
                                    .state = filter.period == null
                                    ? filter.copyWith(
                                        period: AppFormatters.currentPeriod(),
                                        page: 1,
                                      )
                                    : filter.copyWith(
                                        clearPeriod: true,
                                        page: 1,
                                      );
                              },
                              child: Column(
                                children: [
                                  Text(
                                    filter.period != null
                                        ? AppFormatters.periodLabel(
                                            filter.period!,
                                          )
                                        : 'Semua Periode',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppConstants.navyHeader,
                                    ),
                                  ),
                                  Text(
                                    filter.period ?? 'Ketuk untuk bulan ini',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppConstants.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.chevron_right_rounded),
                              onPressed: () => _shiftFilterPeriod(1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _openBulkGenerate,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text('Generate Massal'),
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
                          hintText:
                              'Cari No. Tagihan, Unit, atau Nama Penyewa...',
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
                                        .read(invoicesFilterProvider.notifier)
                                        .state = filter.copyWith(
                                      searchQuery: '',
                                      page: 1,
                                    );
                                  },
                                )
                              : null,
                        ),
                        onChanged: (val) {
                          ref.read(invoicesFilterProvider.notifier).state =
                              filter.copyWith(searchQuery: val, page: 1);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message:
                          'Antrean & Pratinjau Tagih Otomatis WhatsApp H-2',
                      child: OutlinedButton.icon(
                        onPressed: _openWaH2Queue,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: pendingWaCount > 0
                              ? Colors.white
                              : const Color(0xFF065F46),
                          backgroundColor: pendingWaCount > 0
                              ? AppConstants.statusPaid
                              : const Color(0xFFECFDF5),
                          side: BorderSide(
                            color: pendingWaCount > 0
                                ? AppConstants.statusPaid
                                : const Color(0xFFA7F3D0),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                        ),
                        icon: const Icon(Icons.chat_rounded, size: 17),
                        label: Text(
                          pendingWaCount > 0
                              ? 'WA H-2 ($pendingWaCount)'
                              : 'WA H-2',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                invoicesAsync.maybeWhen(
                  data: (data) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: AppConstants.softBackground,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppConstants.borderColor),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: data.towers.contains(filter.tower)
                                  ? filter.tower
                                  : null,
                              isDense: true,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppConstants.textPrimary,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Semua Tower'),
                                ),
                                ...data.towers.map(
                                  (t) => DropdownMenuItem<String?>(
                                    value: t,
                                    child: Text(t),
                                  ),
                                ),
                              ],
                              onChanged: (val) {
                                ref
                                    .read(invoicesFilterProvider.notifier)
                                    .state = filter.copyWith(
                                  tower: val,
                                  clearTower: val == null,
                                  page: 1,
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('Semua'),
                          selected: filter.status == null,
                          onSelected: (_) {
                            ref.read(invoicesFilterProvider.notifier).state =
                                filter.copyWith(clearStatus: true, page: 1);
                          },
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: const Text('Menunggu'),
                          selected: filter.status == InvoiceStatus.pending,
                          onSelected: (_) {
                            ref
                                .read(invoicesFilterProvider.notifier)
                                .state = filter.copyWith(
                              status: InvoiceStatus.pending,
                              page: 1,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: const Text('Terlambat'),
                          selected: filter.status == InvoiceStatus.overdue,
                          onSelected: (_) {
                            ref
                                .read(invoicesFilterProvider.notifier)
                                .state = filter.copyWith(
                              status: InvoiceStatus.overdue,
                              page: 1,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: const Text('Lunas'),
                          selected: filter.status == InvoiceStatus.paid,
                          onSelected: (_) {
                            ref
                                .read(invoicesFilterProvider.notifier)
                                .state = filter.copyWith(
                              status: InvoiceStatus.paid,
                              page: 1,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Invoice Paginated Body
          Expanded(
            child: invoicesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) =>
                  Center(child: Text('Gagal memuat tagihan: $err')),
              data: (data) {
                final pageData = data.pageData;
                if (pageData.items.isEmpty) {
                  return EmptyStateWidget(
                    icon: Icons.receipt_long_rounded,
                    title: 'Belum Ada Tagihan',
                    description: 'Belum ada tagihan untuk filter saat ini. Tambahkan unit berstatus Terisi pada tab Unit lalu tekan "Generate Massal".',
                    actionLabel: 'Generate Massal',
                    onAction: _openBulkGenerate,
                  );
                }

                return Column(
                  children: [
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        itemCount: pageData.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final invoice = pageData.items[index];
                          return _InvoiceCard(
                            invoice: invoice,
                            canRevise: canRevise,
                            canDelete: canDelete,
                            onSend: () => _openSendSheet(invoice),
                            onPay: () => _openPaymentSheet(invoice),
                            onRevise: () => _openReviseDialog(invoice),
                            onDelete: () => _confirmDelete(invoice),
                          );
                        },
                      ),
                    ),
                    // Pagination Footer (25 rows/page for 100–300 units)
                    Container(
                      color: AppConstants.surfaceWhite,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Hal ${pageData.page}/${pageData.totalPages} • ${pageData.totalCount} tagihan (25/hal)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppConstants.textSecondary,
                            ),
                          ),
                          Row(
                            children: [
                              OutlinedButton(
                                onPressed: pageData.hasPrevious
                                    ? () {
                                        ref
                                            .read(
                                              invoicesFilterProvider.notifier,
                                            )
                                            .state = filter.copyWith(
                                          page: pageData.page - 1,
                                        );
                                      }
                                    : null,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                child: const Text('Sebelumnya'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: pageData.hasNext
                                    ? () {
                                        ref
                                            .read(
                                              invoicesFilterProvider.notifier,
                                            )
                                            .state = filter.copyWith(
                                          page: pageData.page + 1,
                                        );
                                      }
                                    : null,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                child: const Text('Berikutnya'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({
    required this.invoice,
    required this.canRevise,
    required this.canDelete,
    required this.onSend,
    required this.onPay,
    required this.onRevise,
    required this.onDelete,
  });

  final Invoice invoice;
  final bool canRevise;
  final bool canDelete;
  final VoidCallback onSend;
  final VoidCallback onPay;
  final VoidCallback onRevise;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final effectiveStatus = invoice.effectiveStatus;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppConstants.navyHeader,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    invoice.unitNumber,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        invoice.tenantName.isNotEmpty
                            ? invoice.tenantName
                            : 'Penyewa Unit ${invoice.unitNumber}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.textPrimary,
                        ),
                      ),
                      Text(
                        '${invoice.tower} • ${invoice.invoiceNumber}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge.fromInvoiceStatus(effectiveStatus),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppConstants.softBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  _AmountRow(
                    label:
                        'Sewa Pokok (${AppFormatters.periodLabel(invoice.period)})',
                    value: AppFormatters.rupiah(invoice.baseRent),
                  ),
                  if (invoice.lateFee > 0) ...[
                    const SizedBox(height: 4),
                    _AmountRow(
                      label: 'Denda Keterlambatan',
                      value: AppFormatters.rupiah(invoice.lateFee),
                      valueColor: AppConstants.statusOverdue,
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Divider(height: 1),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Jatuh Tempo: ${AppFormatters.date(invoice.dueDate)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: effectiveStatus == InvoiceStatus.overdue
                              ? AppConstants.statusOverdue
                              : AppConstants.textSecondary,
                        ),
                      ),
                      Text(
                        AppFormatters.rupiah(invoice.totalAmount),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppConstants.navyHeader,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (invoice.lastSentAt != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.mark_chat_read_outlined,
                    size: 14,
                    color: AppConstants.statusPaid,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Terakhir dikirim via ${invoice.lastSentChannel ?? '-'} (${AppFormatters.dateTime(invoice.lastSentAt!)})',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppConstants.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onSend,
                  icon: const Icon(Icons.send_rounded, size: 15),
                  label: const Text('Kirim (WA/Email)'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: onPay,
                  icon: Icon(
                    invoice.isPaid
                        ? Icons.receipt_outlined
                        : Icons.qr_code_2_rounded,
                    size: 16,
                  ),
                  label: Text(invoice.isPaid ? 'Detail Lunas' : 'QRIS / VA'),
                  style: FilledButton.styleFrom(
                    backgroundColor: invoice.isPaid
                        ? AppConstants.statusPaid
                        : AppConstants.navyPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
                if (canRevise && !invoice.isPaid)
                  OutlinedButton.icon(
                    onPressed: onRevise,
                    icon: const Icon(Icons.edit_note_rounded, size: 16),
                    label: const Text('Revisi'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                if (canDelete)
                  IconButton(
                    tooltip: 'Hapus Tagihan (Khusus Admin)',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppConstants.statusOverdue,
                      size: 20,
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

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppConstants.textSecondary,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? AppConstants.textPrimary,
          ),
        ),
      ],
    );
  }
}
