import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/invoice.dart';
import 'invoices_controller.dart';

class InvoiceSendSheet extends ConsumerStatefulWidget {
  const InvoiceSendSheet({super.key, required this.invoice});

  final Invoice invoice;

  @override
  ConsumerState<InvoiceSendSheet> createState() => _InvoiceSendSheetState();
}

class _InvoiceSendSheetState extends ConsumerState<InvoiceSendSheet> {
  late final TextEditingController _messageController;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    final settings =
        ref.read(appSettingsProvider).valueOrNull ?? AppSettings.defaults();
    final initialText = ref
        .read(notificationServiceProvider)
        .buildInvoiceMessage(
          widget.invoice,
          companyName: settings.effectiveCompanyName,
        );
    _messageController = TextEditingController(text: initialText);
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendWhatsApp() async {
    setState(() => _isSending = true);
    try {
      final result = await ref
          .read(invoicesActionControllerProvider)
          .sendInvoiceWhatsApp(
            widget.invoice,
            customMessage: _messageController.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
      if (result.success) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _sendEmail() async {
    setState(() => _isSending = true);
    try {
      final result = await ref
          .read(invoicesActionControllerProvider)
          .sendInvoiceEmail(
            widget.invoice,
            customMessage: _messageController.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
      if (result.success) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppConstants.borderColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Kirim Tagihan • Unit ${inv.unitNumber}',
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppConstants.navyHeader,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppConstants.softBackground,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppConstants.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      inv.tenantName.isNotEmpty
                          ? inv.tenantName
                          : 'Penyewa Unit ${inv.unitNumber}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'WhatsApp: ${inv.tenantPhone.isNotEmpty ? inv.tenantPhone : '(belum diisi)'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppConstants.textSecondary,
                      ),
                    ),
                    Text(
                      'Email: ${inv.tenantEmail.isNotEmpty ? inv.tenantEmail : '(belum diisi)'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppConstants.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _messageController,
                maxLines: 7,
                style: const TextStyle(fontSize: 12.5, height: 1.4),
                decoration: const InputDecoration(
                  labelText: 'Pratinjau Pesan Tagihan (dapat diedit)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppConstants.statusPaid,
                      ),
                      onPressed: _isSending ? null : _sendWhatsApp,
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text('WhatsApp'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isSending ? null : _sendEmail,
                      icon: const Icon(Icons.email_outlined, size: 18),
                      label: const Text('Email'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: _messageController.text),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Teks tagihan disalin ke clipboard.'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Salin Teks Tagihan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
