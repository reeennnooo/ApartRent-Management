enum UnitStatus {
  occupied('occupied', 'Terisi'),
  vacant('vacant', 'Kosong');

  const UnitStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static UnitStatus fromDb(String value) {
    return UnitStatus.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => UnitStatus.vacant,
    );
  }
}

class ApartmentUnit {
  const ApartmentUnit({
    required this.id,
    required this.unitNumber,
    required this.tower,
    required this.floor,
    required this.unitType,
    required this.tenantName,
    required this.tenantPhone,
    required this.tenantEmail,
    required this.monthlyRent,
    required this.status,
    this.paymentDueDate,
    this.lastPaymentDate,
    this.lastAutoWaDueDate,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String unitNumber;
  final String tower;
  final int floor;
  final String unitType; // Studio, 1BR, 2BR
  final String tenantName;
  final String tenantPhone;
  final String tenantEmail;
  final int monthlyRent;
  final UnitStatus status;

  /// Full date (day, month, year) of monthly rent payment deadline for this unit.
  final DateTime? paymentDueDate;

  /// Full date (day, month, year) when payment was made by the tenant.
  final DateTime? lastPaymentDate;

  /// ISO date (YYYY-MM-DD) of the due date cycle for which H-2 WA reminder was already dispatched.
  final String? lastAutoWaDueDate;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOccupied => status == UnitStatus.occupied;

  /// Day-of-month recurring deadline (e.g. 10 = every 10th of each month).
  int? get monthlyDueDay => paymentDueDate?.day;

  /// Returns true if unit has a due date in the past and no tenant payment recorded yet.
  bool get isOverdueUnpaid {
    if (!isOccupied || paymentDueDate == null || lastPaymentDate != null) {
      return false;
    }
    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);
    final dueOnly = DateTime(
      paymentDueDate!.year,
      paymentDueDate!.month,
      paymentDueDate!.day,
    );
    return dueOnly.isBefore(todayOnly);
  }

  /// Positive if paid after due date, 0 or negative if paid on/before due date.
  int? get paidDaysDiffFromDue {
    if (paymentDueDate == null || lastPaymentDate == null) return null;
    final dueOnly = DateTime(
      paymentDueDate!.year,
      paymentDueDate!.month,
      paymentDueDate!.day,
    );
    final paidOnly = DateTime(
      lastPaymentDate!.year,
      lastPaymentDate!.month,
      lastPaymentDate!.day,
    );
    return paidOnly.difference(dueOnly).inDays;
  }

  ApartmentUnit copyWith({
    String? unitNumber,
    String? tower,
    int? floor,
    String? unitType,
    String? tenantName,
    String? tenantPhone,
    String? tenantEmail,
    int? monthlyRent,
    UnitStatus? status,
    DateTime? paymentDueDate,
    bool clearPaymentDueDate = false,
    DateTime? lastPaymentDate,
    bool clearLastPaymentDate = false,
    String? lastAutoWaDueDate,
    DateTime? updatedAt,
  }) {
    return ApartmentUnit(
      id: id,
      unitNumber: unitNumber ?? this.unitNumber,
      tower: tower ?? this.tower,
      floor: floor ?? this.floor,
      unitType: unitType ?? this.unitType,
      tenantName: tenantName ?? this.tenantName,
      tenantPhone: tenantPhone ?? this.tenantPhone,
      tenantEmail: tenantEmail ?? this.tenantEmail,
      monthlyRent: monthlyRent ?? this.monthlyRent,
      status: status ?? this.status,
      paymentDueDate: clearPaymentDueDate
          ? null
          : (paymentDueDate ?? this.paymentDueDate),
      lastPaymentDate: clearLastPaymentDate
          ? null
          : (lastPaymentDate ?? this.lastPaymentDate),
      lastAutoWaDueDate: lastAutoWaDueDate ?? this.lastAutoWaDueDate,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'unit_number': unitNumber,
      'tower': tower,
      'floor': floor,
      'unit_type': unitType,
      'tenant_name': tenantName,
      'tenant_phone': tenantPhone,
      'tenant_email': tenantEmail,
      'monthly_rent': monthlyRent,
      'status': status.dbValue,
      'payment_due_date': paymentDueDate?.toIso8601String(),
      'last_payment_date': lastPaymentDate?.toIso8601String(),
      'last_auto_wa_due_date': lastAutoWaDueDate,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory ApartmentUnit.fromMap(Map<String, Object?> map) {
    final dueRaw = map['payment_due_date'] as String?;
    final paidRaw = map['last_payment_date'] as String?;
    return ApartmentUnit(
      id: map['id']! as String,
      unitNumber: map['unit_number']! as String,
      tower: map['tower']! as String,
      floor: (map['floor'] as num).toInt(),
      unitType: map['unit_type']! as String,
      tenantName: (map['tenant_name'] as String?) ?? '',
      tenantPhone: (map['tenant_phone'] as String?) ?? '',
      tenantEmail: (map['tenant_email'] as String?) ?? '',
      monthlyRent: (map['monthly_rent'] as num).toInt(),
      status: UnitStatus.fromDb(map['status']! as String),
      paymentDueDate: dueRaw != null && dueRaw.isNotEmpty
          ? DateTime.tryParse(dueRaw)
          : null,
      lastPaymentDate: paidRaw != null && paidRaw.isNotEmpty
          ? DateTime.tryParse(paidRaw)
          : null,
      lastAutoWaDueDate: map['last_auto_wa_due_date'] as String?,
      createdAt:
          DateTime.tryParse((map['created_at'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
