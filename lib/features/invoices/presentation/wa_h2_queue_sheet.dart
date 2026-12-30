import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/auto_wa_reminder_service.dart';
import '../../../core/utils/formatters.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../units/domain/apartment_unit.dart';
import 'auto_wa_reminder_controller.dart';

class WaH2ReminderQueueSheet extends ConsumerStatefulWidget {
  const WaH2ReminderQueueSheet({super.key});

  @override
  ConsumerState<WaH2ReminderQueueSheet> createState() =>
      _WaH2ReminderQueueSheetState();
}

class _WaH2ReminderQueueSheetState
    extends ConsumerState<WaH2ReminderQueueSheet> {
  bool _isBusy = false;
  String? _expandedPreviewId;

  Future<void> _sendSingle(
    WaReminderTarget target, {
    bool forceWaApp = false,
  }) async {
    setState(() => _isBusy = true);
    try {
      final result = await ref
          .read(autoWaReminderControllerProvider)
          .sendSingleTarget(target, forceWhatsAppApp: forceWaApp);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal mengirim WA: $e')));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _runAllAutoDispatch() async {
    setState(() => _isBusy = true);
    try {
      final summary = await ref
          .read(autoWaReminderControllerProvider)
          .runManualCheckAndDispatch();
      if (!mounted) return;
      final msg = summary.usedAutomatedGateway
          ? 'Terkirim otomatis: ${summary.autoSentCount}, gagal: ${summary.failedCount}.'
          : 'Ditemukan ${summary.pendingCount} penyewa jatuh tempo H-2 siap dikirim via WhatsApp.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menjalankan cek H-2: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _samplePreviewMessage(AppSettings settings) {
    final now = DateTime.now();
    final sampleDue = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(Duration(days: settings.autoWaDaysBefore));
    final sampleUnit = ApartmentUnit(
      id: 'preview',
      unitNumber: 'A-1205',
      tower: 'Tower A',
      floor: 12,
      unitType: '1BR',
      tenantName: 'Bapak/Ibu Penyewa',
      tenantPhone: '081234567890',
      tenantEmail: 'penyewa@email.com',
      monthlyRent: 4500000,
      status: UnitStatus.occupied,
      paymentDueDate: sampleDue,
      createdAt: now,
      updatedAt: now,
    );
    return ref
        .read(notificationServiceProvider)
        .buildUnitReminderMessage(
          sampleUnit,
          dueDate: sampleDue,
          companyName: settings.effectiveCompanyName,
          daysUntilDue: settings.autoWaDaysBefore,
        );
  }

  @override
  Widget build(BuildContext context) {
    final targetsAsync = ref.watch(autoWaTargetsProvider);
    final settingsAsync = ref.watch(appSettingsProvider);

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (context, scrollController) {
          final settings = settingsAsync.valueOrNull ?? AppSettings.defaults();
          final daysBefore = settings.autoWaDaysBefore;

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
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppConstants.statusPaid.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.chat_rounded,
                        color: AppConstants.statusPaid,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tagih Otomatis WA (H-$daysBefore)',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.navyHeader,
                            ),
                          ),
                          Text(
                            '${settings.effectiveCompanyName} • ${settings.hasAutomatedWaGateway ? 'Gateway Otomatis Aktif' : 'WhatsApp HP + Notifikasi'}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppConstants.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: targetsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Gagal memuat antrean WA H-$daysBefore: $err',
                      ),
                    ),
                  ),
                  data: (targets) {
                    final pending = targets
                        .where((t) => !t.alreadyReminded)
                        .toList();
                    final reminded = targets
                        .where((t) => t.alreadyReminded)
                        .toList();

                    return ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Summary Banner
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppConstants.navyHeader,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Menunggu Kirim: ${pending.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Sudah Terkirim: ${reminded.length}',
                                    style: const TextStyle(
                                      color: AppConstants.statusPaid,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Menampilkan seluruh tagihan/unit yang jatuh tempo tepat $daysBefore hari dari hari ini (${AppFormatters.fullDate(DateTime.now().add(Duration(days: daysBefore)))}).',
                                style: const TextStyle(
                                  color: Color(0xFFCBD5E1),
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                              if (pending.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppConstants.statusPaid,
                                  ),
                                  onPressed: _isBusy
                                      ? null
                                      : () {
                                          if (settings.hasAutomatedWaGateway) {
                                            _runAllAutoDispatch();
                                          } else {
                                            _sendSingle(pending.first);
                                          }
                                        },
                                  icon: _isBusy
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.send_rounded,
                                          size: 17,
                                        ),
                                  label: Text(
                                    settings.hasAutomatedWaGateway
                                        ? 'Kirim Otomatis Semua Sekarang (${pending.length})'
                                        : 'Kirim Berikutnya via WhatsApp (Unit ${pending.first.unitNumber})',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (targets.isEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: AppConstants.softBackground,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppConstants.borderColor,
                              ),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 40,
                                  color: AppConstants.statusPaid,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Tidak Ada Tagihan Jatuh Tempo H-$daysBefore Hari Ini',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppConstants.navyHeader,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Sistem akan otomatis mendeteksi dan mengingatkan saat ada unit atau tagihan yang jatuh tempo $daysBefore hari lagi.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppConstants.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _PreviewTemplateCard(
                            sampleText: _samplePreviewMessage(settings),
                          ),
                        ] else ...[
                          ...targets.map((target) {
                            final isExpanded = _expandedPreviewId == target.id;
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(13),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppConstants.navyHeader,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            target.unitNumber,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                target.tenantName.isNotEmpty
                                                    ? target.tenantName
                                                    : 'Penyewa Unit ${target.unitNumber}',
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                '${target.tenantPhone} • ${AppFormatters.rupiah(target.totalAmount)}',
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: AppConstants
                                                      .textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                (target.alreadyReminded
                                                        ? AppConstants
                                                              .statusPaid
                                                        : AppConstants
                                                              .statusPending)
                                                    .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            target.alreadyReminded
                                                ? 'Terkirim'
                                                : 'H-${target.daysUntilDue}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: target.alreadyReminded
                                                  ? AppConstants.statusPaid
                                                  : const Color(0xFFB45309),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Jatuh Tempo: ${AppFormatters.fullDate(target.dueDate)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppConstants.navyPrimary,
                                      ),
                                    ),
                                    if (isExpanded) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppConstants.softBackground,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: AppConstants.borderColor,
                                          ),
                                        ),
                                        child: SelectableText(
                                          target.message,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        TextButton.icon(
                                          onPressed: () {
                                            setState(() {
                                              _expandedPreviewId = isExpanded
                                                  ? null
                                                  : target.id;
                                            });
                                          },
                                          icon: Icon(
                                            isExpanded
                                                ? Icons.expand_less_rounded
                                                : Icons.visibility_outlined,
                                            size: 16,
                                          ),
                                          label: Text(
                                            isExpanded
                                                ? 'Tutup Pesan'
                                                : 'Lihat Pesan',
                                          ),
                                        ),
                                        const Spacer(),
                                        FilledButton.icon(
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                AppConstants.statusPaid,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                          ),
                                          onPressed: _isBusy
                                              ? null
                                              : () => _sendSingle(target),
                                          icon: const Icon(
                                            Icons.chat_rounded,
                                            size: 16,
                                          ),
                                          label: Text(
                                            target.alreadyReminded
                                                ? 'Kirim Ulang WA'
                                                : 'Kirim WA',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ],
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

class _PreviewTemplateCard extends StatelessWidget {
  const _PreviewTemplateCard({required this.sampleText});

  final String sampleText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppConstants.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppConstants.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Contoh Template Pesan WA H-2',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppConstants.navyHeader,
                ),
              ),
              IconButton(
                tooltip: 'Salin contoh pesan',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded, size: 17),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: sampleText));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Contoh pesan WA H-2 disalin.'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppConstants.softBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              sampleText,
              style: const TextStyle(
                fontSize: 12,
                height: 1.45,
                color: AppConstants.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
