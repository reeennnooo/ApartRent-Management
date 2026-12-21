import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/app_settings.dart';
import '../domain/settings_repository.dart';

class SqliteSettingsRepository implements SettingsRepository {
  SqliteSettingsRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<AppSettings> getSettings() async {
    final db = await _appDatabase.database;
    final rows = await db.query('app_settings', where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      final defaults = AppSettings.defaults();
      await saveSettings(defaults);
      return defaults;
    }
    return AppSettings.fromMap(rows.first);
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final db = await _appDatabase.database;
    await db.insert(
      'app_settings',
      settings.copyWith(updatedAt: DateTime.now()).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> clearAllOperationalData() async {
    await _appDatabase.clearOperationalData();
  }
}
