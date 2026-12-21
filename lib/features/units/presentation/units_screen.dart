import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/rbac_guard.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/presentation/auth_controller.dart';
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
    final user = ref.watch(currentUserProvider);
    final canManageUnits = RbacGuard.canUser(user, AppPermission.manageUnits);
    final filter = ref.watch(unitsFilterProvider);
    final unitsAsync = ref.watch(unitsDataProvider);

    return Scaffold(
      backgroundColor: AppConstants.softBackground,
      floatingActionButton: canManageUnits
          ? FloatingActionButton.extended(
              onPressed: () => _openUnitForm(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tambah Unit'),
            )
          : null,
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
              // Summary & Read-only RBAC Banner
              Container(
                color: AppConstants.surfaceWhite,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    if (!canManageUnits) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppConstants.softBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppConstants.borderColor),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: AppConstants.navyPrimary,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Mode Baca Saja (Staf Keuangan): Tambah & edit Master Unit khusus Admin.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppConstants.navyPrimary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
                    // Search + Tower + Floor + Status Filters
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
                          // Tower dropdown pill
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
                          // Floor dropdown pill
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
                            ? (canManageUnits
                                  ? 'Database dimulai kosong bersih. Tambahkan unit apartemen pertama Anda untuk mulai mengelola kontrak sewa.'
                                  : 'Belum ada master unit yang ditambahkan oleh Admin.')
                            : 'Coba ubah filter tower, lantai, status, atau kata kunci pencarian.',
                        actionLabel: (data.counts.total == 0 && canManageUnits)
                            ? 'Tambah Unit Pertama'
                            : null,
                        onAction: (data.counts.total == 0 && canManageUnits)
                            ? () => _openUnitForm()
                            : null,
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          14,
                          16,
                          canManageUnits ? 88 : 20,
                        ),
                        itemCount: data.units.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final unit = data.units[index];
                          return _UnitCard(
                            unit: unit,
                            canManage: canManageUnits,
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
    required this.canManage,
    required this.onEdit,
    required this.onDelete,
  });

  final ApartmentUnit unit;
  final bool canManage;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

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
            if (canManage) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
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
                  const SizedBox(width: 8),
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
          ],
        ),
      ),
    );
  }
}
