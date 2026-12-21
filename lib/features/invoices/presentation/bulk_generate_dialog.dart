import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../domain/invoice_repository.dart';
import 'invoices_controller.dart';

class BulkGenerateDialog extends ConsumerStatefulWidget {
  const BulkGenerateDialog({super.key, required this.initialPeriod});

  final String initialPeriod;

  @override
  ConsumerState<BulkGenerateDialog> createState() => _BulkGenerateDialogState();
}

class _BulkGenerateDialogState extends ConsumerState<BulkGenerateDialog> {
  late int _selectedYear;
  late int _selectedMonth;
  late DateTime _dueDate;
  bool _applyLateFeeIfOverdue = false;
  bool _isGenerating = false;
  int _defaultLateFee = AppConstants.defaultLateFee;

  @override
  void initState() {
    super.initState();
    final parts = widget.initialPeriod.split('-');
    final now = DateTime.now();
    _selectedYear = parts.length == 2
        ? (int.tryParse(parts[0]) ?? now.year)
        : now.year;
    _selectedMonth = parts.length == 2
        ? (int.tryParse(parts[1]) ?? now.month)
        : now.month;
    _dueDate = DateTime(
      _selectedYear,
      _selectedMonth,
      AppConstants.defaultDueDay,
    );
    _loadDefaultSettings();
  }

  Future<void> _loadDefaultSettings() async {
    final settings = await ref.read(settingsRepositoryProvider).getSettings();
    if (!mounted) return;
    final safeDay = settings.defaultDueDay.clamp(1, 28);
    setState(() {
      _defaultLateFee = settings.defaultLateFee;
      _dueDate = DateTime(_selectedYear, _selectedMonth, safeDay);
    });
  }

  String get _period =>
      '$_selectedYear-${_selectedMonth.toString().padLeft(2, '0')}';

  void _shiftMonth(int delta) {
    final next = DateTime(_selectedYear, _selectedMonth + delta, 1);
    setState(() {
      _selectedYear = next.year;
      _selectedMonth = next.month;
      final clampedDay = _dueDate.day.clamp(1, 28);
      _dueDate = DateTime(next.year, next.month, clampedDay);
    });
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(_selectedYear - 1, 1, 1),
      lastDate: DateTime(_selectedYear + 2, 12, 31),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _submit() async {
    setState(() => _isGenerating = true);
    try {
      final result = await ref
          .read(invoicesActionControllerProvider)
          .generateBulk(
            period: _period,
            dueDate: _dueDate,
            applyLateFeeIfOverdue: _applyLateFeeIfOverdue,
          );
      if (mounted) {
        Navigator.of(context).pop<BulkGenerateResult>(result);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Generate Tagihan Massal',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppConstants.navyHeader,
        ),
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Membuat tagihan sewa bulanan (Sewa Pokok saja, tanpa IPL/utilitas) untuk seluruh unit berstatus Terisi. Unit yang sudah memiliki tagihan pada periode ini otomatis dilewati.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppConstants.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Periode Tagihan (YYYY-MM)',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppConstants.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppConstants.softBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppConstants.borderColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => _shiftMonth(-1),
                  ),
                  Column(
                    children: [
                      Text(
                        AppFormatters.periodLabel(_period),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.navyHeader,
                        ),
                      ),
                      Text(
                        _period,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => _shiftMonth(1),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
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
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppConstants.textPrimary,
                ),
              ),
              trailing: const Icon(Icons.edit_calendar_outlined, size: 19),
              onTap: _pickDueDate,
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Terapkan denda default jika sudah lewat tempo',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Denda default: ${AppFormatters.rupiah(_defaultLateFee)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppConstants.textSecondary,
                ),
              ),
              value: _applyLateFeeIfOverdue,
              onChanged: (val) => setState(() => _applyLateFeeIfOverdue = val),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isGenerating ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: _isGenerating ? null : _submit,
          icon: _isGenerating
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.auto_awesome_rounded, size: 18),
          label: const Text('Generate Sekarang'),
        ),
      ],
    );
  }
}
