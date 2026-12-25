import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/security/rbac_guard.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/apartment_unit.dart';
import '../domain/unit_repository.dart';

class UnitsFilterState {
  const UnitsFilterState({
    this.tower,
    this.floor,
    this.status,
    this.searchQuery = '',
  });

  final String? tower;
  final int? floor;
  final UnitStatus? status;
  final String searchQuery;

  UnitsFilterState copyWith({
    String? tower,
    bool clearTower = false,
    int? floor,
    bool clearFloor = false,
    UnitStatus? status,
    bool clearStatus = false,
    String? searchQuery,
  }) {
    return UnitsFilterState(
      tower: clearTower ? null : (tower ?? this.tower),
      floor: clearFloor ? null : (floor ?? this.floor),
      status: clearStatus ? null : (status ?? this.status),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class UnitsViewData {
  const UnitsViewData({
    required this.units,
    required this.towers,
    required this.floors,
    required this.counts,
  });

  final List<ApartmentUnit> units;
  final List<String> towers;
  final List<int> floors;
  final UnitSummaryCounts counts;
}

final unitsFilterProvider = StateProvider<UnitsFilterState>(
  (ref) => const UnitsFilterState(),
);

final unitsDataProvider = FutureProvider<UnitsViewData>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  final filter = ref.watch(unitsFilterProvider);
  final repo = ref.watch(unitRepositoryProvider);

  final results = await Future.wait([
    repo.getUnits(
      tower: filter.tower,
      floor: filter.floor,
      status: filter.status,
      searchQuery: filter.searchQuery,
    ),
    repo.getDistinctTowers(),
    repo.getDistinctFloors(tower: filter.tower),
    repo.getCounts(),
  ]);

  return UnitsViewData(
    units: results[0] as List<ApartmentUnit>,
    towers: results[1] as List<String>,
    floors: results[2] as List<int>,
    counts: results[3] as UnitSummaryCounts,
  );
});

class UnitsActionController {
  UnitsActionController(this._ref);

  final Ref _ref;
  static const Uuid _uuid = Uuid();

  Future<void> saveUnit({
    ApartmentUnit? existing,
    required String unitNumber,
    required String tower,
    required int floor,
    required String unitType,
    required String tenantName,
    required String tenantPhone,
    required String tenantEmail,
    required int monthlyRent,
    required UnitStatus status,
    DateTime? paymentDueDate,
    DateTime? lastPaymentDate,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.manageUnits);

    final repo = _ref.read(unitRepositoryProvider);
    final now = DateTime.now();
    final normalizedUnitNumber = unitNumber.trim().toUpperCase();
    final normalizedTower = tower.trim();

    // Prevent duplicate unit number when creating or renaming
    final allUnits = await repo.getUnits(searchQuery: normalizedUnitNumber);
    final duplicate = allUnits.any(
      (u) =>
          u.unitNumber.toUpperCase() == normalizedUnitNumber &&
          u.id != existing?.id,
    );
    if (duplicate) {
      throw Exception('Nomor unit "$normalizedUnitNumber" sudah terdaftar.');
    }

    final isOccupied = status == UnitStatus.occupied;
    final normalizedDue = paymentDueDate != null
        ? DateTime(
            paymentDueDate.year,
            paymentDueDate.month,
            paymentDueDate.day,
          )
        : null;
    final normalizedPaid = (isOccupied && lastPaymentDate != null)
        ? DateTime(
            lastPaymentDate.year,
            lastPaymentDate.month,
            lastPaymentDate.day,
          )
        : null;

    final unit = ApartmentUnit(
      id: existing?.id ?? _uuid.v4(),
      unitNumber: normalizedUnitNumber,
      tower: normalizedTower,
      floor: floor,
      unitType: unitType,
      tenantName: isOccupied ? tenantName.trim() : '',
      tenantPhone: isOccupied ? tenantPhone.trim() : '',
      tenantEmail: isOccupied ? tenantEmail.trim() : '',
      monthlyRent: monthlyRent,
      status: status,
      paymentDueDate: normalizedDue,
      lastPaymentDate: normalizedPaid,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    await repo.upsertUnit(unit);
    final dueLabel = normalizedDue != null
        ? ', Batas bayar ${AppFormatters.fullDate(normalizedDue)}'
        : '';
    final paidLabel = normalizedPaid != null
        ? ', Tgl bayar ${AppFormatters.fullDate(normalizedPaid)}'
        : '';
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: existing == null ? 'CREATE_UNIT' : 'UPDATE_UNIT',
          entityType: 'unit',
          entityId: unit.id,
          details:
              '${existing == null ? 'Menambahkan' : 'Memperbarui'} unit ${unit.unitNumber} (${unit.tower}, Lt. ${unit.floor}, ${unit.unitType}, ${unit.status.label}$dueLabel$paidLabel)',
        );
    notifyDataChanged(_ref);
  }

  /// Quick helper to record or clear the tenant's actual payment date on a unit.
  Future<void> updateTenantPaymentDate({
    required ApartmentUnit unit,
    required DateTime? paymentDate,
  }) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.manageUnits);

    final normalized = paymentDate != null
        ? DateTime(paymentDate.year, paymentDate.month, paymentDate.day)
        : null;

    final updated = unit.copyWith(
      lastPaymentDate: normalized,
      clearLastPaymentDate: normalized == null,
      updatedAt: DateTime.now(),
    );

    await _ref.read(unitRepositoryProvider).upsertUnit(updated);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'UPDATE_UNIT_PAYMENT_DATE',
          entityType: 'unit',
          entityId: unit.id,
          details: normalized != null
              ? 'Mencatat tanggal bayar penyewa unit ${unit.unitNumber}: ${AppFormatters.fullDate(normalized)}'
              : 'Mengosongkan tanggal bayar penyewa unit ${unit.unitNumber}',
        );
    notifyDataChanged(_ref);
  }

  Future<void> deleteUnit(ApartmentUnit unit) async {
    final actor = _ref.read(currentUserProvider);
    RbacGuard.ensure(actor, AppPermission.manageUnits);

    await _ref.read(unitRepositoryProvider).deleteUnit(unit.id);
    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: actor!,
          action: 'DELETE_UNIT',
          entityType: 'unit',
          entityId: unit.id,
          details: 'Menghapus unit ${unit.unitNumber} (${unit.tower})',
        );
    notifyDataChanged(_ref);
  }
}

final unitsActionControllerProvider = Provider<UnitsActionController>(
  (ref) => UnitsActionController(ref),
);
