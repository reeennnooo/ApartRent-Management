import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../domain/apartment_unit.dart';
import 'unit_form_dialog.dart';
import 'units_controller.dart';

class UnitsScreen extends ConsumerStatefulWidget {
  const UnitsScreen({super.key});

  @override
  ConsumerState<UnitsScreen> createState() => _UnitsScreenState();
}

class _UnitsScreenState extends ConsumerState<UnitsScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openUnitForm([ApartmentUnit? unit]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => UnitFormDialog(existingUnit: unit),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            unit == null
                ? 'Unit baru berhasil ditambahkan.'
                : 'Data unit ${unit.unitNumber} berhasil diperbarui.',
          ),
        ),
      );
    }
  }

  Future<void> _quickRecordPaymentDate(ApartmentUnit unit) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'Tanggal Pembayaran Unit ${unit.unitNumber}',
      initialDate: unit.lastPaymentDate ?? now,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2040, 12, 31),
    );
    if (picked == null || !mounted) return;
    try {
      await ref
          .read(unitsActionControllerProvider)
          .updateTenantPaymentDate(unit: unit, paymentDate: picked);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tanggal pembayaran unit ${unit.unitNumber} dicatat: ${AppFormatters.fullDate(picked)}.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _confirmDelete(ApartmentUnit unit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Master Unit?'),
        content: Text(
          'Unit ${unit.unitNumber} (${unit.tower}) akan dihapus dari daftar Master Unit. Tagihan historis yang sudah tercatat tetap tersimpan.',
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
      await ref.read(unitsActionControllerProvider).deleteUnit(unit);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unit ${unit.unitNumber} berhasil dihapus.')),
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
    final filter = ref.watch(unitsFilterProvider);
    final unitsAsync = ref.watch(unitsDataProvider);

    return Scaffold(
      backgroundColor: AppConstants.softBackground,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openUnitForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Unit'),
      ),
      body: unitsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Gagal memuat daftar unit: $err'),
          ),
        ),
        data: (data) {
          return Column(
            children: [
              // Summary & Filters Header
              Container(
                color: AppConstants.surfaceWhite,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _MiniStatChip(
                          label: 'Total Unit',
                          value: '${data.counts.total}',
                          color: AppConstants.navyPrimary,
                        ),
                        const SizedBox(width: 8),
                        _MiniStatChip(
                          label: 'Terisi',
                          value: '${data.counts.occupied}',
                          color: AppConstants.statusPaid,
                        ),
                        const SizedBox(width: 8),
                        _MiniStatChip(
                          label: 'Kosong',
                          value: '${data.counts.vacant}',
                          color: AppConstants.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Cari No. Unit, nama penyewa, tower, HP...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: filter.searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  ref.read(unitsFilterProvider.notifier).state =
                                      filter.copyWith(searchQuery: '');
                                },
                              )
                            : null,
                      ),
                      onChanged: (val) {
                        ref.read(unitsFilterProvider.notifier).state = filter
                            .copyWith(searchQuery: val);
                      },
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterDropdown<String?>(
                            label: filter.tower ?? 'Semua Tower',
                            value: filter.tower,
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
                                  .read(unitsFilterProvider.notifier)
                                  .state = filter.copyWith(
                                tower: val,
                                clearTower: val == null,
                                clearFloor: true,
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          _FilterDropdown<int?>(
                            label: filter.floor != null
                                ? 'Lantai ${filter.floor}'
                                : 'Semua Lantai',
                            value: filter.floor,
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('Semua Lantai'),
                              ),
                              ...data.floors.map(
                                (f) => DropdownMenuItem<int?>(
                                  value: f,
                                  child: Text('Lantai $f'),
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              ref
                                  .read(unitsFilterProvider.notifier)
                                  .state = filter.copyWith(
                                floor: val,
                                clearFloor: val == null,
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            label: const Text('Semua'),
                            selected: filter.status == null,
                            onSelected: (_) {
                              ref.read(unitsFilterProvider.notifier).state =
                                  filter.copyWith(clearStatus: true);
                            },
                          ),
                          const SizedBox(width: 6),
                          FilterChip(
                            label: const Text('Terisi'),
                            selected: filter.status == UnitStatus.occupied,
                            onSelected: (_) {
                              ref.read(unitsFilterProvider.notifier).state =
                                  filter.copyWith(status: UnitStatus.occupied);
                            },
                          ),
                          const SizedBox(width: 6),
                          FilterChip(
                            label: const Text('Kosong'),
                            selected: filter.status == UnitStatus.vacant,
                            onSelected: (_) {
                              ref.read(unitsFilterProvider.notifier).state =
                                  filter.copyWith(status: UnitStatus.vacant);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: data.units.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.apartment_rounded,
                        title: data.counts.total == 0
                            ? 'Belum Ada Data Unit'
                            : 'Tidak Ada Unit yang Cocok',
                        description: data.counts.total == 0
                            ? 'Database dimulai kosong bersih. Tambahkan unit apartemen pertama Anda lengkap dengan batas tanggal pembayaran bulanan.'
                            : 'Coba ubah filter tower, lantai, status, atau kata kunci pencarian.',
                        actionLabel: data.counts.total == 0
                            ? 'Tambah Unit Pertama'
                            : null,
                        onAction: data.counts.total == 0
                            ? () => _openUnitForm()
                            : null,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                        itemCount: data.units.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final unit = data.units[index];
                          return _UnitCard(
                            unit: unit,
                            onRecordPaymentDate: () =>
                                _quickRecordPaymentDate(unit),
                            onEdit: () => _openUnitForm(unit),
                            onDelete: () => _confirmDelete(unit),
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

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppConstants.softBackground,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppConstants.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppConstants.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppConstants.softBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppConstants.borderColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppConstants.textPrimary,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({
    required this.unit,
    required this.onRecordPaymentDate,
    required this.onEdit,
    required this.onDelete,
  });

  final ApartmentUnit unit;
  final VoidCallback onRecordPaymentDate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dueDate = unit.paymentDueDate;
    final paidDate = unit.lastPaymentDate;
    final paidDiff = unit.paidDaysDiffFromDue;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                    unit.unitNumber,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${unit.tower} • Lantai ${unit.floor}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.textPrimary,
                        ),
                      ),
                      Text(
                        'Tipe ${unit.unitType}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge.fromUnitStatus(unit.status),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Tarif Sewa Bulanan',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppConstants.textSecondary,
                  ),
                ),
                Text(
                  AppFormatters.rupiah(unit.monthlyRent),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppConstants.navyPrimary,
                  ),
                ),
              ],
            ),

            // Per-unit Monthly Due Date & Actual Tenant Payment Date Indicator Box
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppConstants.softBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: unit.isOverdueUnpaid
                      ? AppConstants.statusOverdue.withValues(alpha: 0.45)
                      : AppConstants.borderColor,
                ),
              ),
              child: Column(
                children: [
                  // 1. Batas Pembayaran Setiap Bulan (Tanggal, Bulan, Tahun)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        unit.isOverdueUnpaid
                            ? Icons.event_busy_rounded
                            : Icons.event_available_rounded,
                        size: 17,
                        color: unit.isOverdueUnpaid
                            ? AppConstants.statusOverdue
                            : AppConstants.navyPrimary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Batas Pembayaran Setiap Bulan',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppConstants.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dueDate != null
                                  ? AppFormatters.fullDate(dueDate)
                                  : 'Belum diatur',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: unit.isOverdueUnpaid
                                    ? AppConstants.statusOverdue
                                    : AppConstants.navyHeader,
                              ),
                            ),
                            if (dueDate != null)
                              Text(
                                'Jatuh tempo rutin setiap tanggal ${dueDate.day} tiap bulan',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppConstants.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1),
                  ),
                  // 2. Tanggal Pembayaran Dilakukan oleh Penyewa (Tanggal, Bulan, Tahun)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        paidDate != null
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 17,
                        color: paidDate != null
                            ? AppConstants.statusPaid
                            : (unit.isOverdueUnpaid
                                  ? AppConstants.statusOverdue
                                  : AppConstants.statusPending),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Pembayaran Dilakukan Penyewa',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppConstants.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    paidDate != null
                                        ? AppFormatters.fullDate(paidDate)
                                        : (unit.isOccupied
                                              ? 'Belum dibayar'
                                              : '- (Unit kosong)'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: paidDate != null
                                          ? AppConstants.statusPaid
                                          : (unit.isOverdueUnpaid
                                                ? AppConstants.statusOverdue
                                                : AppConstants.textSecondary),
                                    ),
                                  ),
                                ),
                                if (paidDiff != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (paidDiff <= 0
                                                  ? AppConstants.statusPaid
                                                  : AppConstants.statusOverdue)
                                              .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      paidDiff <= 0
                                          ? 'Tepat Waktu'
                                          : 'Telat $paidDiff hari',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: paidDiff <= 0
                                            ? AppConstants.statusPaid
                                            : AppConstants.statusOverdue,
                                      ),
                                    ),
                                  )
                                else if (unit.isOverdueUnpaid)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppConstants.statusOverdue
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Lewat Tempo',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppConstants.statusOverdue,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (unit.isOccupied) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppConstants.softBackground,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.person_rounded,
                          size: 15,
                          color: AppConstants.navyPrimary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            unit.tenantName.isNotEmpty
                                ? unit.tenantName
                                : 'Penyewa belum diisi',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.phone_outlined,
                          size: 14,
                          color: AppConstants.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          unit.tenantPhone.isNotEmpty ? unit.tenantPhone : '-',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppConstants.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (unit.tenantEmail.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.email_outlined,
                            size: 14,
                            color: AppConstants.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              unit.tenantEmail,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppConstants.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                if (unit.isOccupied)
                  OutlinedButton.icon(
                    onPressed: onRecordPaymentDate,
                    icon: const Icon(Icons.event_note_rounded, size: 16),
                    label: const Text('Catat Tgl Bayar'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Hapus'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppConstants.statusOverdue,
                    side: const BorderSide(color: AppConstants.statusOverdue),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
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
