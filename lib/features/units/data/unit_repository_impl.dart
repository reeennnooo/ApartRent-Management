import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/apartment_unit.dart';
import '../domain/unit_repository.dart';

class SqliteUnitRepository implements UnitRepository {
  SqliteUnitRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<List<ApartmentUnit>> getUnits({
    String? tower,
    int? floor,
    UnitStatus? status,
    String? searchQuery,
  }) async {
    final db = await _appDatabase.database;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (tower != null && tower.isNotEmpty) {
      whereClauses.add('tower = ?');
      args.add(tower);
    }
    if (floor != null) {
      whereClauses.add('floor = ?');
      args.add(floor);
    }
    if (status != null) {
      whereClauses.add('status = ?');
      args.add(status.dbValue);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim()}%';
      whereClauses.add(
        '(unit_number LIKE ? OR tenant_name LIKE ? OR tower LIKE ? OR tenant_phone LIKE ? OR tenant_email LIKE ?)',
      );
      args.addAll([q, q, q, q, q]);
    }

    final rows = await db.query(
      'units',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'tower ASC, floor ASC, unit_number ASC',
    );

    return rows.map(ApartmentUnit.fromMap).toList();
  }

  @override
  Future<List<String>> getDistinctTowers() async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT tower FROM units ORDER BY tower ASC',
    );
    return rows
        .map((row) => (row['tower'] as String?) ?? '')
        .where((t) => t.isNotEmpty)
        .toList();
  }

  @override
  Future<List<int>> getDistinctFloors({String? tower}) async {
    final db = await _appDatabase.database;
    final rows = tower != null && tower.isNotEmpty
        ? await db.rawQuery(
            'SELECT DISTINCT floor FROM units WHERE tower = ? ORDER BY floor ASC',
            [tower],
          )
        : await db.rawQuery(
            'SELECT DISTINCT floor FROM units ORDER BY floor ASC',
          );
    return rows.map((row) => (row['floor'] as num).toInt()).toList();
  }

  @override
  Future<UnitSummaryCounts> getCounts() async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery('''
      SELECT
        COUNT(*) AS total,
        SUM(CASE WHEN status = 'occupied' THEN 1 ELSE 0 END) AS occupied,
        SUM(CASE WHEN status = 'vacant' THEN 1 ELSE 0 END) AS vacant
      FROM units
    ''');
    final row = rows.first;
    return UnitSummaryCounts(
      total: ((row['total'] as num?) ?? 0).toInt(),
      occupied: ((row['occupied'] as num?) ?? 0).toInt(),
      vacant: ((row['vacant'] as num?) ?? 0).toInt(),
    );
  }

  @override
  Future<ApartmentUnit?> getById(String id) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'units',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ApartmentUnit.fromMap(rows.first);
  }

  @override
  Future<void> upsertUnit(ApartmentUnit unit) async {
    final db = await _appDatabase.database;
    await db.insert(
      'units',
      unit.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteUnit(String id) async {
    final db = await _appDatabase.database;
    await db.delete('units', where: 'id = ?', whereArgs: [id]);
  }
}
