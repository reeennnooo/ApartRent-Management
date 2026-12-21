import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../domain/invoice.dart';
import 'invoices_controller.dart';

class InvoicePaymentSheet extends ConsumerStatefulWidget {
  const InvoicePaymentSheet({super.key, required this.invoice});

  final Invoice invoice;

  @override
  ConsumerState<InvoicePaymentSheet> createState() =>
      _InvoicePaymentSheetState();
}

class _InvoicePaymentSheetState extends ConsumerState<InvoicePaymentSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Invoice _invoice;
  late String _selectedBank;
  Timer? _countdownTimer;
  Duration _remainingQris = Duration.zero;
  bool _isBusy = false;
  String? _statusBanner;

  @override
  void initState() {
    super.initState();
    _invoice = widget.invoice;
    _selectedBank = _invoice.vaBank ?? AppConstants.vaBanks.first;
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex:
          (_invoice.paymentChannel ?? '').toUpperCase().startsWith('VA')
          ? 1
          : 0,
    );
    _syncCountdown();
    _startTimer();

    // Auto-generate QRIS if unpaid and no active QRIS yet
    if (!_invoice.isPaid &&
        (_invoice.qrisPayload == null || _remainingQris <= Duration.zero)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_invoice.isPaid) {
          _generateQris();
        }
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(_syncCountdown);
    });
  }

  void _syncCountdown() {
    final expiresAt = _invoice.qrisExpiresAt;
    if (expiresAt == null) {
      _remainingQris = Duration.zero;
      return;
    }
    final diff = expiresAt.difference(DateTime.now());
    _remainingQris = diff.isNegative ? Duration.zero : diff;
  }

  Future<void> _generateQris() async {
    setState(() {
      _isBusy = true;
      _statusBanner = null;
    });
    try {
      final res = await ref
          .read(invoicesActionControllerProvider)
          .createQris(_invoice);
      if (!mounted) return;
      setState(() {
        _invoice = res.invoice;
        _statusBanner = res.charge.statusMessage;
        _syncCountdown();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal membuat QRIS: $e')));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _generateVa(String bank) async {
    setState(() {
      _selectedBank = bank;
      _isBusy = true;
      _statusBanner = null;
    });
    try {
      final res = await ref
          .read(invoicesActionControllerProvider)
          .createVirtualAccount(_invoice, bank);
      if (!mounted) return;
      setState(() {
        _invoice = res.invoice;
        _statusBanner = res.charge.statusMessage;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal membuat VA $bank: $e')));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _copyVaNumber(String vaNumber) async {
    await Clipboard.setData(ClipboardData(text: vaNumber));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Nomor VA $vaNumber disalin ke clipboard.')),
    );
  }

  Future<void> _checkStatus() async {
    setState(() => _isBusy = true);
    try {
      final res = await ref
          .read(invoicesActionControllerProvider)
          .checkMidtransStatus(_invoice);
      if (!mounted) return;
      if (res.updatedInvoice != null) {
        setState(() {
          _invoice = res.updatedInvoice!;
          _statusBanner = 'Pembayaran terverifikasi LUNAS dari Midtrans.';
        });
      } else {
        setState(() {
          _statusBanner =
              'Status Midtrans (${res.status.orderId}): ${res.status.transactionStatus.toUpperCase()}${res.status.isSimulated ? ' [Simulasi]' : ''}';
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _simulateWebhookPaid() async {
    setState(() => _isBusy = true);
    try {
      final channel = _tabController.index == 0 ? 'QRIS' : 'VA $_selectedBank';
      final res = await ref
          .read(invoicesActionControllerProvider)
          .processWebhookSettlement(invoice: _invoice, paymentChannel: channel);
      if (!mounted) return;
      setState(() {
        _invoice = res.invoice;
        _statusBanner =
            'Webhook SHA-512 terverifikasi! Tagihan Lunas via ${res.verification.paymentChannel} (Kuitansi: ${res.invoice.receiptNumber}).';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pembayaran LUNAS • Kuitansi ${res.invoice.receiptNumber}',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isQrisExpired = _remainingQris <= Duration.zero;

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        minChildSize: 0.6,
        maxChildSize: 0.96,
        builder: (context, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppConstants.borderColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pembayaran Midtrans • Unit ${_invoice.unitNumber}',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.navyHeader,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_invoice.invoiceNumber} • ${AppFormatters.periodLabel(_invoice.period)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppConstants.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge.fromInvoiceStatus(_invoice.effectiveStatus),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              // Total Summary Banner
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppConstants.navyHeader,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Total Tagihan Sewa',
                          style: TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppFormatters.rupiah(_invoice.totalAmount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Pokok: ${AppFormatters.rupiah(_invoice.baseRent)}',
                          style: const TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontSize: 11,
                          ),
                        ),
                        if (_invoice.lateFee > 0)
                          Text(
                            'Denda: ${AppFormatters.rupiah(_invoice.lateFee)}',
                            style: const TextStyle(
                              color: AppConstants.statusPending,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (_statusBanner != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _invoice.isPaid
                        ? AppConstants.statusPaid.withValues(alpha: 0.12)
                        : AppConstants.softBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _invoice.isPaid
                          ? AppConstants.statusPaid.withValues(alpha: 0.4)
                          : AppConstants.borderColor,
                    ),
                  ),
                  child: Text(
                    _statusBanner!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _invoice.isPaid
                          ? AppConstants.statusPaid
                          : AppConstants.navyPrimary,
                    ),
                  ),
                ),

              if (_invoice.isPaid)
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(20),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppConstants.statusPaid.withValues(
                            alpha: 0.08,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppConstants.statusPaid.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              size: 48,
                              color: AppConstants.statusPaid,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Tagihan Sudah Lunas',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppConstants.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'No. Kuitansi: ${_invoice.receiptNumber ?? '-'}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppConstants.navyPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Kanal: ${_invoice.paymentChannel ?? '-'} • ID Midtrans: ${_invoice.midtransTransactionId ?? '-'}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppConstants.textSecondary,
                              ),
                            ),
                            if (_invoice.paidAt != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Waktu Lunas: ${AppFormatters.dateTime(_invoice.paidAt!)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppConstants.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => ref
                                        .read(pdfReceiptServiceProvider)
                                        .printReceipt(_invoice),
                                    icon: const Icon(
                                      Icons.print_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Cetak PDF'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => ref
                                        .read(pdfReceiptServiceProvider)
                                        .shareReceipt(_invoice),
                                    icon: const Icon(
                                      Icons.picture_as_pdf_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Simpan / Bagikan'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppConstants.softBackground,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      indicator: BoxDecoration(
                        color: AppConstants.navyPrimary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      labelColor: Colors.white,
                      unselectedLabelColor: AppConstants.textSecondary,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      tabs: const [
                        Tab(text: 'QRIS Dinamis'),
                        Tab(text: 'Virtual Account'),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      // TAB 1: Dynamic QRIS with 15-minute countdown
                      ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(20),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppConstants.surfaceWhite,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppConstants.borderColor,
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Batas Waktu QRIS (15 Menit)',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppConstants.textSecondary,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isQrisExpired
                                            ? AppConstants.statusOverdue
                                                  .withValues(alpha: 0.12)
                                            : AppConstants.statusPending
                                                  .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.timer_outlined,
                                            size: 15,
                                            color: isQrisExpired
                                                ? AppConstants.statusOverdue
                                                : AppConstants.statusPending,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            isQrisExpired
                                                ? 'Kedaluwarsa'
                                                : AppFormatters.countdown(
                                                    _remainingQris,
                                                  ),
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: isQrisExpired
                                                  ? AppConstants.statusOverdue
                                                  : const Color(0xFFB45309),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                if (_isBusy)
                                  const SizedBox(
                                    height: 200,
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  )
                                else if (_invoice.qrisPayload != null &&
                                    !isQrisExpired)
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppConstants.borderColor,
                                      ),
                                    ),
                                    child: QrImageView(
                                      data: _invoice.qrisPayload!,
                                      version: QrVersions.auto,
                                      size: 205,
                                      backgroundColor: Colors.white,
                                    ),
                                  )
                                else
                                  Container(
                                    height: 180,
                                    alignment: Alignment.center,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.qr_code_2_rounded,
                                          size: 56,
                                          color: AppConstants.textSecondary,
                                        ),
                                        const SizedBox(height: 8),
                                        const Text(
                                          'QRIS belum dibuat atau sudah kedaluwarsa.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: AppConstants.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        FilledButton.icon(
                                          onPressed: _generateQris,
                                          icon: const Icon(
                                            Icons.refresh_rounded,
                                            size: 18,
                                          ),
                                          label: const Text(
                                            'Buat QRIS Baru (15 Menit)',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 12),
                                Text(
                                  'Order ID: ${_invoice.midtransOrderId ?? '-'}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppConstants.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed: _isBusy ? null : _generateQris,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('Perbarui QRIS Dinamis'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _buildWebhookControls(),
                        ],
                      ),

                      // TAB 2: Virtual Account (BCA, Mandiri, BNI, BRI)
                      ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(20),
                        children: [
                          const Text(
                            'Pilih Bank Virtual Account',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: AppConstants.vaBanks.map((bank) {
                              final selected = _selectedBank == bank;
                              return ChoiceChip(
                                label: Text('VA $bank'),
                                selected: selected,
                                selectedColor: AppConstants.navyPrimary,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : AppConstants.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                                onSelected: _isBusy
                                    ? null
                                    : (_) => _generateVa(bank),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppConstants.softBackground,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppConstants.borderColor,
                              ),
                            ),
                            child:
                                _invoice.vaNumber != null &&
                                    _invoice.vaBank == _selectedBank
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Virtual Account ${_invoice.vaBank}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppConstants.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: SelectableText(
                                              _invoice.vaNumber!,
                                              style: const TextStyle(
                                                fontSize: 21,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.2,
                                                color: AppConstants.navyHeader,
                                              ),
                                            ),
                                          ),
                                          FilledButton.icon(
                                            onPressed: () => _copyVaNumber(
                                              _invoice.vaNumber!,
                                            ),
                                            icon: const Icon(
                                              Icons.copy_rounded,
                                              size: 16,
                                            ),
                                            label: const Text('Salin VA'),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Order ID: ${_invoice.midtransOrderId ?? '-'}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppConstants.textSecondary,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'Nomor Virtual Account $_selectedBank belum dibuat untuk tagihan ini.',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppConstants.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      FilledButton.icon(
                                        onPressed: _isBusy
                                            ? null
                                            : () => _generateVa(_selectedBank),
                                        icon: const Icon(
                                          Icons.account_balance_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          'Buat Virtual Account $_selectedBank',
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 14),
                          _buildWebhookControls(),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildWebhookControls() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppConstants.softBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppConstants.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Rekonsiliasi & Webhook Midtrans',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppConstants.navyHeader,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Gunakan Cek Status untuk sinkronisasi API Midtrans, atau Simulasi Webhook Lunas untuk menguji handler SHA-512 & penerbitan kuitansi otomatis.',
            style: TextStyle(
              fontSize: 11.5,
              color: AppConstants.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isBusy ? null : _checkStatus,
                  icon: const Icon(Icons.sync_rounded, size: 17),
                  label: const Text('Cek Status'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppConstants.statusPaid,
                  ),
                  onPressed: _isBusy ? null : _simulateWebhookPaid,
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Simulasi Lunas'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
