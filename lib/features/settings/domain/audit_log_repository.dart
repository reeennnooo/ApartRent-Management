import '../../auth/domain/app_user.dart';
import 'audit_log.dart';

abstract class AuditLogRepository {
  Future<void> record({
    required AppUser actor,
    required String action,
    required String entityType,
    String entityId = '',
    String details = '',
  });

  Future<List<AuditLog>> getLogs({String? searchQuery, int limit = 100});
}
