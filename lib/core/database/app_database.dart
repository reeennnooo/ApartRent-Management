import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';

/// Local SQLite database manager for ApartRent Management.
///
/// Initializes in a CLEAN EMPTY state for operational tables (`units`,
/// `invoices`, `audit_logs`), seeding only the single Admin account and
/// default application settings.
class AppDatabase {
  AppDatabase({this.factory, this.customPath});

  static const String dbFileName = 'apartrent_management.db';
  static const int dbVersion = 3;

  final DatabaseFactory? factory;
  final String? customPath;

  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    _database = await _open();
    return _database!;
  }

  Future<Database> _open() async {
    final dbFactory = factory ?? databaseFactory;
    final String dbPath;
    if (customPath != null) {
      dbPath = customPath!;
    } else {
      final databasesPath = await dbFactory.getDatabasesPath();
      dbPath = p.join(databasesPath, dbFileName);
    }

    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: dbVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<Set<String>> _getColumnNames(Database db, String tableName) async {
    final rows = await db.rawQuery('PRAGMA table_info($tableName)');
    return rows.map((row) => (row['name'] as String?) ?? '').toSet();
  }

  /// Preserves all existing SQLite tables and records across in-place APK updates.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.delete('users', where: "role != 'admin'");

      final adminCountRows = await db.rawQuery(
        "SELECT COUNT(*) AS cnt FROM users WHERE role = 'admin'",
      );
      final adminCount = ((adminCountRows.first['cnt'] as num?) ?? 0).toInt();
      if (adminCount == 0) {
        await db.insert('users', {
          'id': 'usr_admin_1',
          'name': 'Admin Utama',
          'email': 'admin@apartrent.id',
          'role': 'admin',
          'pin': AppConstants.defaultPin,
          'updated_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      final unitCols = await _getColumnNames(db, 'units');
      if (!unitCols.contains('payment_due_date')) {
        await db.execute('ALTER TABLE units ADD COLUMN payment_due_date TEXT');
      }
      if (!unitCols.contains('last_payment_date')) {
        await db.execute('ALTER TABLE units ADD COLUMN last_payment_date TEXT');
      }
    }

    if (oldVersion < 3) {
      final unitCols = await _getColumnNames(db, 'units');
      if (!unitCols.contains('last_auto_wa_due_date')) {
        await db.execute(
          'ALTER TABLE units ADD COLUMN last_auto_wa_due_date TEXT',
        );
      }

      final invCols = await _getColumnNames(db, 'invoices');
      if (invCols.isNotEmpty && !invCols.contains('auto_wa_reminded_at')) {
        await db.execute(
          'ALTER TABLE invoices ADD COLUMN auto_wa_reminded_at TEXT',
        );
      }

      final settingCols = await _getColumnNames(db, 'app_settings');
      if (settingCols.isNotEmpty) {
        if (!settingCols.contains('auto_wa_enabled')) {
          await db.execute(
            'ALTER TABLE app_settings ADD COLUMN auto_wa_enabled INTEGER NOT NULL DEFAULT 1',
          );
        }
        if (!settingCols.contains('auto_wa_days_before')) {
          await db.execute(
            'ALTER TABLE app_settings ADD COLUMN auto_wa_days_before INTEGER NOT NULL DEFAULT 2',
          );
        }
        if (!settingCols.contains('auto_wa_send_hour')) {
          await db.execute(
            'ALTER TABLE app_settings ADD COLUMN auto_wa_send_hour INTEGER NOT NULL DEFAULT 9',
          );
        }
        if (!settingCols.contains('auto_wa_company_name')) {
          await db.execute(
            "ALTER TABLE app_settings ADD COLUMN auto_wa_company_name TEXT NOT NULL DEFAULT 'PT Sahabat Sakinah Amanah'",
          );
        }
        if (!settingCols.contains('wa_gateway_provider')) {
          await db.execute(
            "ALTER TABLE app_settings ADD COLUMN wa_gateway_provider TEXT NOT NULL DEFAULT 'wa_link'",
          );
        }
        if (!settingCols.contains('wa_gateway_url')) {
          await db.execute(
            "ALTER TABLE app_settings ADD COLUMN wa_gateway_url TEXT NOT NULL DEFAULT ''",
          );
        }
        if (!settingCols.contains('wa_gateway_token')) {
          await db.execute(
            "ALTER TABLE app_settings ADD COLUMN wa_gateway_token TEXT NOT NULL DEFAULT ''",
          );
        }
      }
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        role TEXT NOT NULL,
        pin TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE units (
        id TEXT PRIMARY KEY,
        unit_number TEXT NOT NULL UNIQUE,
        tower TEXT NOT NULL,
        floor INTEGER NOT NULL,
        unit_type TEXT NOT NULL,
        tenant_name TEXT NOT NULL DEFAULT '',
        tenant_phone TEXT NOT NULL DEFAULT '',
        tenant_email TEXT NOT NULL DEFAULT '',
        monthly_rent INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'vacant',
        payment_due_date TEXT,
        last_payment_date TEXT,
        last_auto_wa_due_date TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE invoices (
        id TEXT PRIMARY KEY,
        invoice_number TEXT NOT NULL UNIQUE,
        unit_id TEXT NOT NULL,
        unit_number_snapshot TEXT NOT NULL,
        tower_snapshot TEXT NOT NULL,
        floor_snapshot INTEGER NOT NULL DEFAULT 1,
        tenant_name_snapshot TEXT NOT NULL DEFAULT '',
        tenant_phone_snapshot TEXT NOT NULL DEFAULT '',
        tenant_email_snapshot TEXT NOT NULL DEFAULT '',
        period TEXT NOT NULL,
        base_rent INTEGER NOT NULL,
        late_fee INTEGER NOT NULL DEFAULT 0,
        total_amount INTEGER NOT NULL,
        due_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        midtrans_order_id TEXT,
        midtrans_transaction_id TEXT,
        payment_channel TEXT,
        va_bank TEXT,
        va_number TEXT,
        qris_payload TEXT,
        qris_expires_at TEXT,
        receipt_number TEXT,
        paid_at TEXT,
        last_sent_at TEXT,
        last_sent_channel TEXT,
        auto_wa_reminded_at TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(unit_id, period)
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        midtrans_server_key TEXT NOT NULL DEFAULT '',
        midtrans_client_key TEXT NOT NULL DEFAULT '',
        midtrans_webhook_url TEXT NOT NULL DEFAULT 'https://api.apartrent.local/webhooks/midtrans',
        midtrans_is_production INTEGER NOT NULL DEFAULT 0,
        default_late_fee INTEGER NOT NULL DEFAULT 50000,
        default_due_day INTEGER NOT NULL DEFAULT 10,
        api_base_url TEXT NOT NULL DEFAULT '',
        auto_wa_enabled INTEGER NOT NULL DEFAULT 1,
        auto_wa_days_before INTEGER NOT NULL DEFAULT 2,
        auto_wa_send_hour INTEGER NOT NULL DEFAULT 9,
        auto_wa_company_name TEXT NOT NULL DEFAULT 'PT Sahabat Sakinah Amanah',
        wa_gateway_provider TEXT NOT NULL DEFAULT 'wa_link',
        wa_gateway_url TEXT NOT NULL DEFAULT '',
        wa_gateway_token TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE audit_logs (
        id TEXT PRIMARY KEY,
        actor_id TEXT NOT NULL,
        actor_name TEXT NOT NULL,
        actor_role TEXT NOT NULL,
        action TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL DEFAULT '',
        details TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    // Performance indexes for 100–300+ units and thousands of historical invoices
    await db.execute(
      'CREATE INDEX idx_units_tower_floor ON units(tower, floor, unit_number)',
    );
    await db.execute('CREATE INDEX idx_units_status ON units(status)');
    await db.execute(
      'CREATE INDEX idx_invoices_period_status ON invoices(period, status)',
    );
    await db.execute(
      'CREATE INDEX idx_invoices_tower ON invoices(tower_snapshot)',
    );
    await db.execute(
      'CREATE INDEX idx_invoices_due_date ON invoices(due_date)',
    );
    await db.execute('CREATE INDEX idx_invoices_paid_at ON invoices(paid_at)');
    await db.execute(
      'CREATE INDEX idx_audit_logs_created_at ON audit_logs(created_at DESC)',
    );

    await _seedDefaultAccountsAndSettings(db);
  }

  Future<void> _seedDefaultAccountsAndSettings(Database db) async {
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();

    // Single Admin account (name, email, and PIN editable by Admin)
    batch.insert('users', {
      'id': 'usr_admin_1',
      'name': 'Admin Utama',
      'email': 'admin@apartrent.id',
      'role': 'admin',
      'pin': AppConstants.defaultPin,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    batch.insert('app_settings', {
      'id': 1,
      'midtrans_server_key': '',
      'midtrans_client_key': '',
      'midtrans_webhook_url': 'https://api.apartrent.local/webhooks/midtrans',
      'midtrans_is_production': 0,
      'default_late_fee': AppConstants.defaultLateFee,
      'default_due_day': AppConstants.defaultDueDay,
      'api_base_url': '',
      'auto_wa_enabled': 1,
      'auto_wa_days_before': AppConstants.defaultAutoWaDaysBefore,
      'auto_wa_send_hour': AppConstants.defaultAutoWaSendHour,
      'auto_wa_company_name': AppConstants.defaultCompanyName,
      'wa_gateway_provider': 'wa_link',
      'wa_gateway_url': '',
      'wa_gateway_token': '',
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    await batch.commit(noResult: true);
  }

  /// Clears all operational data (invoices, units, audit logs) back to a
  /// clean empty state while keeping user accounts and app settings intact.
  Future<void> clearOperationalData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('invoices');
      await txn.delete('units');
      await txn.delete('audit_logs');
    });
  }

  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
      _database = null;
    }
  }
}
