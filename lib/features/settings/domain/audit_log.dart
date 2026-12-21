import '../../auth/domain/app_user.dart';

class AuditLog {
  const AuditLog({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.details,
    required this.createdAt,
  });

  final String id;
  final String actorId;
  final String actorName;
  final UserRole actorRole;
  final String action;
  final String entityType;
  final String entityId;
  final String details;
  final DateTime createdAt;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'actor_id': actorId,
      'actor_name': actorName,
      'actor_role': actorRole.dbValue,
      'action': action,
      'entity_type': entityType,
      'entity_id': entityId,
      'details': details,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory AuditLog.fromMap(Map<String, Object?> map) {
    return AuditLog(
      id: map['id']! as String,
      actorId: map['actor_id']! as String,
      actorName: map['actor_name']! as String,
      actorRole: UserRole.fromDb(map['actor_role']! as String),
      action: map['action']! as String,
      entityType: map['entity_type']! as String,
      entityId: (map['entity_id'] as String?) ?? '',
      details: (map['details'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((map['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
