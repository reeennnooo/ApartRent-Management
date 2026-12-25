import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';

/// Local SQLite database manager for ApartRent Management.
///
/// Initializes in a CLEAN EMPTY state for operational tables (`units`,
/// `invoices`, `audit_logs`), seeding only the default 1 Admin + 4 Finance
/// Staff account slots and default application settings.
class AppDatabase {
  AppDatabase({this.factory, this.customPath});

  static const String dbFileName = 'apartrent_management.db';
  static const int dbVersion = 1;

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

  /// Preserves all existing SQLite tables and records across in-place APK updates.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Future schema migrations go here using ALTER TABLE / CREATE TABLE IF NOT EXISTS
    // so existing units, invoices, payments, settings, and audit logs are never lost.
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

    // 1 default Admin + 4 default Finance Staff (editable by Admin)
    final defaultUsers = [
      {
        'id': 'usr_admin_1',
        'name': 'Admin Utama',
        'email': 'admin@apartrent.id',
        'role': 'admin',
        'pin': AppConstants.defaultPin,
        'updated_at': now,
      },
      {
        'id': 'usr_staff_1',
        'name': 'Staf Keuangan 1',
        'email': 'staf1@apartrent.id',
        'role': 'finance_staff',
        'pin': AppConstants.defaultPin,
        'updated_at': now,
      },
      {
        'id': 'usr_staff_2',
        'name': 'Staf Keuangan 2',
        'email': 'staf2@apartrent.id',
        'role': 'finance_staff',
        'pin': AppConstants.defaultPin,
        'updated_at': now,
      },
      {
        'id': 'usr_staff_3',
        'name': 'Staf Keuangan 3',
        'email': 'staf3@apartrent.id',
        'role': 'finance_staff',
        'pin': AppConstants.defaultPin,
        'updated_at': now,
      },
      {
        'id': 'usr_staff_4',
        'name': 'Staf Keuangan 4',
        'email': 'staf4@apartrent.id',
        'role': 'finance_staff',
        'pin': AppConstants.defaultPin,
        'updated_at': now,
      },
    ];

    for (final user in defaultUsers) {
      batch.insert('users', user, conflictAlgorithm: ConflictAlgorithm.ignore);
    }

    batch.insert('app_settings', {
      'id': 1,
      'midtrans_server_key': '',
      'midtrans_client_key': '',
      'midtrans_webhook_url': 'https://api.apartrent.local/webhooks/midtrans',
      'midtrans_is_production': 0,
      'default_late_fee': AppConstants.defaultLateFee,
      'default_due_day': AppConstants.defaultDueDay,
      'api_base_url': '',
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
