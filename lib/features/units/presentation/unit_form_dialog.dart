import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../domain/apartment_unit.dart';
import 'units_controller.dart';

class UnitFormDialog extends ConsumerStatefulWidget {
  const UnitFormDialog({super.key, this.existingUnit});

  final ApartmentUnit? existingUnit;

  @override
  ConsumerState<UnitFormDialog> createState() => _UnitFormDialogState();
}

class _UnitFormDialogState extends ConsumerState<UnitFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _unitNumberCtrl;
  late final TextEditingController _towerCtrl;
  late final TextEditingController _floorCtrl;
  late final TextEditingController _rentCtrl;
  late final TextEditingController _tenantNameCtrl;
  late final TextEditingController _tenantPhoneCtrl;
  late final TextEditingController _tenantEmailCtrl;

  late String _unitType;
  late UnitStatus _status;
  bool _isSaving = false;

  bool get _isEdit => widget.existingUnit != null;

  @override
  void initState() {
    super.initState();
    final u = widget.existingUnit;
    _unitNumberCtrl = TextEditingController(text: u?.unitNumber ?? '');
    _towerCtrl = TextEditingController(text: u?.tower ?? 'Tower A');
    _floorCtrl = TextEditingController(text: u != null ? '${u.floor}' : '1');
    _rentCtrl = TextEditingController(
      text: u != null ? '${u.monthlyRent}' : '',
    );
    _tenantNameCtrl = TextEditingController(text: u?.tenantName ?? '');
    _tenantPhoneCtrl = TextEditingController(text: u?.tenantPhone ?? '');
    _tenantEmailCtrl = TextEditingController(text: u?.tenantEmail ?? '');
    _unitType = u?.unitType ?? AppConstants.unitTypes.first;
    _status = u?.status ?? UnitStatus.occupied;
  }

  @override
  void dispose() {
    _unitNumberCtrl.dispose();
    _towerCtrl.dispose();
    _floorCtrl.dispose();
    _rentCtrl.dispose();
    _tenantNameCtrl.dispose();
    _tenantPhoneCtrl.dispose();
    _tenantEmailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      await ref
          .read(unitsActionControllerProvider)
          .saveUnit(
            existing: widget.existingUnit,
            unitNumber: _unitNumberCtrl.text,
            tower: _towerCtrl.text,
            floor: int.tryParse(_floorCtrl.text.trim()) ?? 1,
            unitType: _unitType,
            tenantName: _tenantNameCtrl.text,
            tenantPhone: _tenantPhoneCtrl.text,
            tenantEmail: _tenantEmailCtrl.text,
            monthlyRent: AppFormatters.parseRupiahInput(_rentCtrl.text),
            status: _status,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOccupied = _status == UnitStatus.occupied;

    return AlertDialog(
      title: Text(
        _isEdit
            ? 'Edit Unit ${widget.existingUnit!.unitNumber}'
            : 'Tambah Unit Baru',
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppConstants.navyHeader,
        ),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _unitNumberCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Nomor Unit *',
                          hintText: 'Mis. A-1205',
                        ),
                        validator: (val) => (val == null || val.trim().isEmpty)
                            ? 'Wajib diisi'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _towerCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Tower *',
                          hintText: 'Mis. Tower A',
                        ),
                        validator: (val) => (val == null || val.trim().isEmpty)
                            ? 'Wajib diisi'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _floorCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Lantai *',
                          hintText: '12',
                        ),
                        validator: (val) {
                          final n = int.tryParse((val ?? '').trim());
                          if (n == null || n < 1) return 'Minimal 1';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _unitType,
                        decoration: const InputDecoration(
                          labelText: 'Tipe Unit *',
                        ),
                        items: AppConstants.unitTypes
                            .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _unitType = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rentCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Tarif Sewa Bulanan (Rp) *',
                    hintText: 'Mis. 4500000',
                    prefixText: 'Rp ',
                  ),
                  validator: (val) {
                    final amount = AppFormatters.parseRupiahInput(val ?? '');
                    if (amount <= 0) return 'Tarif sewa harus lebih dari 0';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                const Text(
                  'Status Okupansi Unit',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppConstants.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<UnitStatus>(
                  segments: const [
                    ButtonSegment(
                      value: UnitStatus.occupied,
                      label: Text('Terisi'),
                      icon: Icon(Icons.person_rounded, size: 17),
                    ),
                    ButtonSegment(
                      value: UnitStatus.vacant,
                      label: Text('Kosong'),
                      icon: Icon(Icons.meeting_room_outlined, size: 17),
                    ),
                  ],
                  selected: {_status},
                  onSelectionChanged: (set) {
                    setState(() => _status = set.first);
                  },
                ),
                if (isOccupied) ...[
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                  const Text(
                    'Data Penyewa & Kontak Penagihan',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _tenantNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Penyewa *',
                      prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                    ),
                    validator: (val) {
                      if (!isOccupied) return null;
                      return (val == null || val.trim().isEmpty)
                          ? 'Nama penyewa wajib diisi jika unit terisi'
                          : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _tenantPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'No. HP / WhatsApp *',
                      hintText: '0812xxxxxxxx',
                      prefixIcon: Icon(Icons.phone_outlined, size: 19),
                    ),
                    validator: (val) {
                      if (!isOccupied) return null;
                      if (val == null || val.trim().length < 9) {
                        return 'Masukkan nomor HP/WA valid';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _tenantEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email Penyewa',
                      hintText: 'penyewa@email.com',
                      prefixIcon: Icon(Icons.email_outlined, size: 19),
                    ),
                    validator: (val) {
                      if (!isOccupied) return null;
                      final text = (val ?? '').trim();
                      if (text.isNotEmpty && !text.contains('@')) {
                        return 'Format email tidak valid';
                      }
                      return null;
                    },
                  ),
                ],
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
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_isEdit ? 'Simpan Perubahan' : 'Tambah Unit'),
        ),
      ],
    );
  }
}
