enum UserRole {
  admin('admin', 'Admin'),
  financeStaff('finance_staff', 'Staf Keuangan');

  const UserRole(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static UserRole fromDb(String value) {
    return UserRole.values.firstWhere(
      (role) => role.dbValue == value,
      orElse: () => UserRole.financeStaff,
    );
  }
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.pin,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String pin;
  final DateTime updatedAt;

  bool get isAdmin => role == UserRole.admin;
  bool get isFinanceStaff => role == UserRole.financeStaff;

  AppUser copyWith({
    String? name,
    String? email,
    UserRole? role,
    String? pin,
    DateTime? updatedAt,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      pin: pin ?? this.pin,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role.dbValue,
      'pin': pin,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory AppUser.fromMap(Map<String, Object?> map) {
    return AppUser(
      id: map['id']! as String,
      name: map['name']! as String,
      email: map['email']! as String,
      role: UserRole.fromDb(map['role']! as String),
      pin: (map['pin'] as String?) ?? '123456',
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
