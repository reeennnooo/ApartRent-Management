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
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOccupied => status == UnitStatus.occupied;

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
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory ApartmentUnit.fromMap(Map<String, Object?> map) {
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
      createdAt:
          DateTime.tryParse((map['created_at'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
