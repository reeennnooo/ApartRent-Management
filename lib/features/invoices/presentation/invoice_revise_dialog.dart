import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../domain/invoice.dart';
import 'invoices_controller.dart';

class InvoiceReviseDialog extends ConsumerStatefulWidget {
  const InvoiceReviseDialog({super.key, required this.invoice});

  final Invoice invoice;

  @override
  ConsumerState<InvoiceReviseDialog> createState() =>
      _InvoiceReviseDialogState();
}

class _InvoiceReviseDialogState extends ConsumerState<InvoiceReviseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _baseRentCtrl;
  late final TextEditingController _lateFeeCtrl;
  late final TextEditingController _notesCtrl;
  late DateTime _dueDate;
  int _defaultLateFee = AppConstants.defaultLateFee;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _baseRentCtrl = TextEditingController(text: '${widget.invoice.baseRent}');
    _lateFeeCtrl = TextEditingController(text: '${widget.invoice.lateFee}');
    _notesCtrl = TextEditingController(text: widget.invoice.notes ?? '');
    _dueDate = widget.invoice.dueDate;
    _loadDefaultLateFee();
  }

  Future<void> _loadDefaultLateFee() async {
    final settings = await ref.read(settingsRepositoryProvider).getSettings();
    if (!mounted) return;
    setState(() => _defaultLateFee = settings.defaultLateFee);
  }

  @override
  void dispose() {
    _baseRentCtrl.dispose();
    _lateFeeCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int get _computedTotal {
    return AppFormatters.parseRupiahInput(_baseRentCtrl.text) +
        AppFormatters.parseRupiahInput(_lateFeeCtrl.text);
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(invoicesActionControllerProvider)
          .reviseInvoice(
            invoice: widget.invoice,
            baseRent: AppFormatters.parseRupiahInput(_baseRentCtrl.text),
            lateFee: AppFormatters.parseRupiahInput(_lateFeeCtrl.text),
            dueDate: _dueDate,
            notes: _notesCtrl.text,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Revisi Tagihan ${widget.invoice.unitNumber}',
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppConstants.navyHeader,
        ),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${widget.invoice.invoiceNumber} • ${AppFormatters.periodLabel(widget.invoice.period)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppConstants.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _baseRentCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Sewa Pokok (Rp) *',
                    prefixText: 'Rp ',
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (val) {
                    if (AppFormatters.parseRupiahInput(val ?? '') <= 0) {
                      return 'Sewa pokok harus lebih dari 0';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _lateFeeCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Denda Keterlambatan Opsional (Rp)',
                    prefixText: 'Rp ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: Text(
                      'Isi Denda Default (${AppFormatters.rupiah(_defaultLateFee)})',
                    ),
                    onPressed: () {
                      setState(() {
                        _lateFeeCtrl.text = '$_defaultLateFee';
                      });
                    },
                  ),
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: AppConstants.borderColor),
                  ),
                  leading: const Icon(
                    Icons.event_rounded,
                    color: AppConstants.navyPrimary,
                  ),
                  title: const Text(
                    'Tanggal Jatuh Tempo',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppConstants.textSecondary,
                    ),
                  ),
                  subtitle: Text(
                    AppFormatters.date(_dueDate),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: _pickDueDate,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Revisi (Opsional)',
                    hintText:
                        'Mis. penyesuaian denda atau kesepakatan jatuh tempo',
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppConstants.softBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppConstants.borderColor),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Tagihan Baru',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        AppFormatters.rupiah(_computedTotal),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppConstants.navyHeader,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Simpan Revisi'),
        ),
      ],
    );
  }
}
