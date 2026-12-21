import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../auth/domain/app_user.dart';
import '../domain/audit_log.dart';
import '../domain/audit_log_repository.dart';

class SqliteAuditLogRepository implements AuditLogRepository {
  SqliteAuditLogRepository(this._appDatabase);

  final AppDatabase _appDatabase;
  static const Uuid _uuid = Uuid();

  @override
  Future<void> record({
    required AppUser actor,
    required String action,
    required String entityType,
    String entityId = '',
    String details = '',
  }) async {
    final db = await _appDatabase.database;
    final entry = AuditLog(
      id: _uuid.v4(),
      actorId: actor.id,
      actorName: actor.name,
      actorRole: actor.role,
      action: action,
      entityType: entityType,
      entityId: entityId,
      details: details,
      createdAt: DateTime.now(),
    );
    await db.insert('audit_logs', entry.toMap());
  }

  @override
  Future<List<AuditLog>> getLogs({String? searchQuery, int limit = 100}) async {
    final db = await _appDatabase.database;
    String? where;
    List<Object?>? args;

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim()}%';
      where = 'actor_name LIKE ? OR action LIKE ? OR entity_type LIKE ? OR details LIKE ?';
      args = [q, q, q, q];
    }

    final rows = await db.query(
      'audit_logs',
      where: where,
      whereArgs: args,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(AuditLog.fromMap).toList();
  }
}
