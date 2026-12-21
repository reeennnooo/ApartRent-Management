import '../../../core/database/app_database.dart';
import '../domain/app_user.dart';
import '../domain/user_repository.dart';

class SqliteUserRepository implements UserRepository {
  SqliteUserRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<AppUser>> getAllUsers() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'users',
      orderBy: "CASE WHEN role = 'admin' THEN 0 ELSE 1 END, id ASC",
    );
    return rows.map(AppUser.fromMap).toList();
  }

  @override
  Future<AppUser?> getById(String id) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  @override
  Future<AppUser?> authenticate({
    required String email,
    required String pin,
  }) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'users',
      where: 'LOWER(email) = LOWER(?) AND pin = ?',
      whereArgs: [email.trim(), pin.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  @override
  Future<void> updateUser(AppUser user) async {
    final db = await _appDatabase.database;
    await db.update(
      'users',
      user.copyWith(updatedAt: DateTime.now()).toMap(),
      where: 'id = ?',
      whereArgs: [user.id],
    );
  }
}
