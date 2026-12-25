import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import '../../dashboard/domain/dashboard_summary.dart';
import '../../units/domain/apartment_unit.dart';
import '../../units/domain/unit_repository.dart';
import '../domain/invoice.dart';
import '../domain/invoice_repository.dart';

class SqliteInvoiceRepository implements InvoiceRepository {
  SqliteInvoiceRepository(this._appDatabase);

  final AppDatabase _appDatabase;
  static const Uuid _uuid = Uuid();

  @override
  Future<void> syncOverdueStatuses() async {
    final db = await _appDatabase.database;
    final now = DateTime.now();
    final startOfToday = DateTime(
      now.year,
      now.month,
      now.day,
    ).toIso8601String();
    final updatedAt = now.toIso8601String();

    await db.rawUpdate(
      '''
      UPDATE invoices
      SET status = 'overdue', updated_at = ?
      WHERE status = 'pending' AND due_date < ?
      ''',
      [updatedAt, startOfToday],
    );

    await db.rawUpdate(
      '''
      UPDATE invoices
      SET status = 'pending', updated_at = ?
      WHERE status = 'overdue' AND due_date >= ?
      ''',
      [updatedAt, startOfToday],
    );
  }

  @override
  Future<PaginatedInvoices> getInvoices({
    String? period,
    String? tower,
    InvoiceStatus? status,
    String? searchQuery,
    int page = 1,
    int pageSize = AppConstants.invoicePageSize,
  }) async {
    await syncOverdueStatuses();
    final db = await _appDatabase.database;

    final whereClauses = <String>[];
    final args = <Object?>[];

    if (period != null && period.isNotEmpty) {
      whereClauses.add('period = ?');
      args.add(period);
    }
    if (tower != null && tower.isNotEmpty) {
      whereClauses.add('tower_snapshot = ?');
      args.add(tower);
    }
    if (status != null) {
      whereClauses.add('status = ?');
      args.add(status.dbValue);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim()}%';
      whereClauses.add(
        '(invoice_number LIKE ? OR unit_number_snapshot LIKE ? OR tenant_name_snapshot LIKE ? OR tower_snapshot LIKE ?)',
      );
      args.addAll([q, q, q, q]);
    }

    final whereSql = whereClauses.isEmpty ? null : whereClauses.join(' AND ');

    final countRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM invoices${whereSql != null ? ' WHERE $whereSql' : ''}',
      args,
    );
    final totalCount = ((countRows.first['cnt'] as num?) ?? 0).toInt();

    final safePage = page < 1 ? 1 : page;
    final offset = (safePage - 1) * pageSize;

    final rows = await db.query(
      'invoices',
      where: whereSql,
      whereArgs: args.isEmpty ? null : args,
      orderBy: "CASE status WHEN 'overdue' THEN 0 WHEN 'pending' THEN 1 ELSE 2 END, due_date ASC, tower_snapshot ASC, unit_number_snapshot ASC",
      limit: pageSize,
      offset: offset,
    );

    return PaginatedInvoices(
      items: rows.map(Invoice.fromMap).toList(),
      totalCount: totalCount,
      page: safePage,
      pageSize: pageSize,
    );
  }

  @override
  Future<List<Invoice>> getPaidInvoices({
    String? period,
    String? searchQuery,
  }) async {
    final db = await _appDatabase.database;
    final whereClauses = <String>["status = 'paid'"];
    final args = <Object?>[];

    if (period != null && period.isNotEmpty) {
      whereClauses.add('period = ?');
      args.add(period);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim()}%';
      whereClauses.add(
        '(receipt_number LIKE ? OR midtrans_transaction_id LIKE ? OR invoice_number LIKE ? OR unit_number_snapshot LIKE ? OR tenant_name_snapshot LIKE ?)',
      );
      args.addAll([q, q, q, q, q]);
    }

    final rows = await db.query(
      'invoices',
      where: whereClauses.join(' AND '),
      whereArgs: args,
      orderBy: 'paid_at DESC, updated_at DESC',
    );
    return rows.map(Invoice.fromMap).toList();
  }

  @override
  Future<List<String>> getDistinctPeriods() async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT period FROM invoices ORDER BY period DESC',
    );
    return rows
        .map((r) => (r['period'] as String?) ?? '')
        .where((p) => p.isNotEmpty)
        .toList();
  }

  @override
  Future<List<String>> getDistinctTowers() async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT tower FROM (
        SELECT tower FROM units
        UNION
        SELECT tower_snapshot AS tower FROM invoices
      ) ORDER BY tower ASC
    ''');
    return rows
        .map((r) => (r['tower'] as String?) ?? '')
        .where((t) => t.isNotEmpty)
        .toList();
  }

  @override
  Future<Invoice?> getById(String id) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'invoices',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Invoice.fromMap(rows.first);
  }

  @override
  Future<BulkGenerateResult> generateBulkForOccupiedUnits({
    required String period,
    required DateTime dueDate,
    int defaultLateFee = 0,
    bool applyLateFeeIfOverdue = false,
  }) async {
    final db = await _appDatabase.database;
    final occupiedRows = await db.query(
      'units',
      where: "status = 'occupied'",
      orderBy: 'tower ASC, floor ASC, unit_number ASC',
    );
    final occupiedUnits = occupiedRows.map(ApartmentUnit.fromMap).toList();

    if (occupiedUnits.isEmpty) {
      return BulkGenerateResult(
        createdCount: 0,
        skippedCount: 0,
        totalOccupiedUnits: 0,
        period: period,
      );
    }

    final existingRows = await db.query(
      'invoices',
      columns: ['unit_id'],
      where: 'period = ?',
      whereArgs: [period],
    );
    final existingUnitIds = existingRows
        .map((row) => row['unit_id'] as String)
        .toSet();

    final countExistingRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM invoices WHERE period = ?',
      [period],
    );
    var sequence = ((countExistingRows.first['cnt'] as num?) ?? 0).toInt();

    final now = DateTime.now();
    final todayDateOnly = DateTime(now.year, now.month, now.day);
    final defaultDueOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);

    final periodParts = period.split('-');
    final periodYear = periodParts.length == 2
        ? (int.tryParse(periodParts[0]) ?? defaultDueOnly.year)
        : defaultDueOnly.year;
    final periodMonth = periodParts.length == 2
        ? (int.tryParse(periodParts[1]) ?? defaultDueOnly.month)
        : defaultDueOnly.month;
    final daysInPeriodMonth = DateTime(periodYear, periodMonth + 1, 0).day;

    var createdCount = 0;
    var skippedCount = 0;
    final compactPeriod = period.replaceAll('-', '');

    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final unit in occupiedUnits) {
        if (existingUnitIds.contains(unit.id)) {
          skippedCount++;
          continue;
        }
        sequence++;
        final seqStr = sequence.toString().padLeft(4, '0');
        final cleanUnit = unit.unitNumber.replaceAll(
          RegExp(r'[^A-Za-z0-9]'),
          '',
        );
        final invoiceNumber = 'INV/$compactPeriod/$cleanUnit-$seqStr';

        // Use unit's recurring monthly due day if configured, otherwise fallback to bulk dueDate
        final DateTime unitDueDate;
        if (unit.paymentDueDate != null) {
          final clampedDay = unit.paymentDueDate!.day.clamp(
            1,
            daysInPeriodMonth,
          );
          unitDueDate = DateTime(periodYear, periodMonth, clampedDay);
        } else {
          unitDueDate = defaultDueOnly;
        }
        final isUnitOverdue = unitDueDate.isBefore(todayDateOnly);
        final lateFee = (applyLateFeeIfOverdue && isUnitOverdue)
            ? defaultLateFee
            : 0;

        final invoice = Invoice(
          id: _uuid.v4(),
          invoiceNumber: invoiceNumber,
          unitId: unit.id,
          unitNumber: unit.unitNumber,
          tower: unit.tower,
          floor: unit.floor,
          tenantName: unit.tenantName,
          tenantPhone: unit.tenantPhone,
          tenantEmail: unit.tenantEmail,
          period: period,
          baseRent: unit.monthlyRent,
          lateFee: lateFee,
          totalAmount: unit.monthlyRent + lateFee,
          dueDate: unitDueDate,
          status: isUnitOverdue ? InvoiceStatus.overdue : InvoiceStatus.pending,
          createdAt: now,
          updatedAt: now,
        );

        batch.insert(
          'invoices',
          invoice.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );

        // Keep unit's displayed monthly deadline in sync with generated period
        if (unit.paymentDueDate == null ||
            unit.paymentDueDate!.isBefore(unitDueDate)) {
          batch.update(
            'units',
            {
              'payment_due_date': unitDueDate.toIso8601String(),
              'updated_at': now.toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [unit.id],
          );
        }
        createdCount++;
      }
      await batch.commit(noResult: true);
    });

    return BulkGenerateResult(
      createdCount: createdCount,
      skippedCount: skippedCount,
      totalOccupiedUnits: occupiedUnits.length,
      period: period,
    );
  }

  @override
  Future<void> updateInvoice(Invoice invoice) async {
    final db = await _appDatabase.database;
    final now = DateTime.now();
    final updated = invoice.copyWith(
      totalAmount: invoice.baseRent + invoice.lateFee,
      updatedAt: now,
    );
    await db.update(
      'invoices',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [invoice.id],
    );
  }

  @override
  Future<Invoice> savePaymentInitiation({
    required String invoiceId,
    required String orderId,
    required String transactionId,
    required String paymentChannel,
    String? vaBank,
    String? vaNumber,
    String? qrisPayload,
    DateTime? qrisExpiresAt,
  }) async {
    final db = await _appDatabase.database;
    final existing = await getById(invoiceId);
    if (existing == null) {
      throw StateError('Tagihan tidak ditemukan.');
    }

    final updated = existing.copyWith(
      midtransOrderId: orderId,
      midtransTransactionId: transactionId,
      paymentChannel: paymentChannel,
      vaBank: vaBank ?? existing.vaBank,
      vaNumber: vaNumber ?? existing.vaNumber,
      qrisPayload: qrisPayload ?? existing.qrisPayload,
      qrisExpiresAt: qrisExpiresAt ?? existing.qrisExpiresAt,
      updatedAt: DateTime.now(),
    );

    await db.update(
      'invoices',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [invoiceId],
    );
    return updated;
  }

  @override
  Future<Invoice> markAsPaid({
    required String invoiceId,
    required String midtransOrderId,
    required String midtransTransactionId,
    required String paymentChannel,
    required DateTime paidAt,
  }) async {
    final db = await _appDatabase.database;
    final existing = await getById(invoiceId);
    if (existing == null) {
      throw StateError('Tagihan tidak ditemukan.');
    }

    final receiptNumber =
        existing.receiptNumber ??
        await _generateReceiptNumber(db, existing.period);

    final now = DateTime.now();
    final updated = existing.copyWith(
      status: InvoiceStatus.paid,
      midtransOrderId: midtransOrderId,
      midtransTransactionId: midtransTransactionId,
      paymentChannel: paymentChannel,
      receiptNumber: receiptNumber,
      paidAt: paidAt,
      updatedAt: now,
    );

    final paidDateOnly = DateTime(paidAt.year, paidAt.month, paidAt.day);
    await db.transaction((txn) async {
      await txn.update(
        'invoices',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [invoiceId],
      );
      await txn.update(
        'units',
        {
          'last_payment_date': paidDateOnly.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [existing.unitId],
      );
    });
    return updated;
  }

  Future<String> _generateReceiptNumber(Database db, String period) async {
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM invoices WHERE period = ? AND status = 'paid' AND receipt_number IS NOT NULL",
      [period],
    );
    final nextSeq = ((rows.first['cnt'] as num?) ?? 0).toInt() + 1;
    final compactPeriod = period.replaceAll('-', '');
    final suffix = DateTime.now().millisecondsSinceEpoch % 100;
    return 'KWT/$compactPeriod/${nextSeq.toString().padLeft(4, '0')}-${suffix.toString().padLeft(2, '0')}';
  }

  @override
  Future<void> recordNotificationSent({
    required String invoiceId,
    required String channel,
    required DateTime sentAt,
  }) async {
    final db = await _appDatabase.database;
    await db.update(
      'invoices',
      {
        'last_sent_at': sentAt.toIso8601String(),
        'last_sent_channel': channel,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [invoiceId],
    );
  }

  @override
  Future<void> deleteInvoice(String id) async {
    final db = await _appDatabase.database;
    await db.delete('invoices', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<DashboardSummary> getDashboardSummary(String period) async {
    await syncOverdueStatuses();
    final db = await _appDatabase.database;

    // 1. Occupancy counts
    final unitRows = await db.rawQuery('''
      SELECT
        COUNT(*) AS total,
        SUM(CASE WHEN status = 'occupied' THEN 1 ELSE 0 END) AS occupied,
        SUM(CASE WHEN status = 'vacant' THEN 1 ELSE 0 END) AS vacant
      FROM units
    ''');
    final uRow = unitRows.first;
    final unitCounts = UnitSummaryCounts(
      total: ((uRow['total'] as num?) ?? 0).toInt(),
      occupied: ((uRow['occupied'] as num?) ?? 0).toInt(),
      vacant: ((uRow['vacant'] as num?) ?? 0).toInt(),
    );

    // 2. Period KPI aggregates
    final kpiRows = await db.rawQuery(
      '''
      SELECT
        COUNT(*) AS billed_count,
        COALESCE(SUM(total_amount), 0) AS billed_amount,
        SUM(CASE WHEN status = 'paid' THEN 1 ELSE 0 END) AS paid_count,
        COALESCE(SUM(CASE WHEN status = 'paid' THEN total_amount ELSE 0 END), 0) AS paid_amount,
        COALESCE(SUM(CASE WHEN status != 'paid' THEN total_amount ELSE 0 END), 0) AS unpaid_amount,
        SUM(CASE WHEN status = 'pending' THEN 1 ELSE 0 END) AS pending_count,
        SUM(CASE WHEN status = 'overdue' THEN 1 ELSE 0 END) AS overdue_count
      FROM invoices
      WHERE period = ?
      ''',
      [period],
    );
    final kRow = kpiRows.first;

    // 3. Monthly revenue for last 6 months anchored at selected period
    final periodParts = period.split('-');
    final anchorYear = periodParts.length == 2
        ? (int.tryParse(periodParts[0]) ?? DateTime.now().year)
        : DateTime.now().year;
    final anchorMonth = periodParts.length == 2
        ? (int.tryParse(periodParts[1]) ?? DateTime.now().month)
        : DateTime.now().month;
    final last6Periods = AppFormatters.lastMonthsPeriods(
      6,
      anchor: DateTime(anchorYear, anchorMonth, 1),
    );
    final placeholders = List.filled(last6Periods.length, '?').join(',');
    final trendRows = await db.rawQuery('''
      SELECT
        period,
        COALESCE(SUM(CASE WHEN status = 'paid' THEN total_amount ELSE 0 END), 0) AS paid_amount,
        COALESCE(SUM(total_amount), 0) AS billed_amount
      FROM invoices
      WHERE period IN ($placeholders)
      GROUP BY period
      ''', last6Periods);
    final trendMap = <String, Map<String, Object?>>{
      for (final r in trendRows) r['period']! as String: r,
    };
    final monthlyRevenue = last6Periods.map((p) {
      final row = trendMap[p];
      return MonthlyRevenuePoint(
        period: p,
        paidAmount: ((row?['paid_amount'] as num?) ?? 0).toInt(),
        billedAmount: ((row?['billed_amount'] as num?) ?? 0).toInt(),
      );
    }).toList();

    // 4. Payment channel breakdown (QRIS vs VA across paid invoices in selected period, or all if period empty)
    final channelRows = await db.rawQuery(
      '''
      SELECT payment_channel, COUNT(*) AS cnt, COALESCE(SUM(total_amount), 0) AS amount
      FROM invoices
      WHERE status = 'paid' AND period = ?
      GROUP BY payment_channel
      ''',
      [period],
    );

    var qrisCount = 0;
    var qrisAmount = 0;
    var vaCount = 0;
    var vaAmount = 0;
    final vaByBankCounts = <String, int>{};

    for (final row in channelRows) {
      final channel = ((row['payment_channel'] as String?) ?? 'QRIS').trim();
      final cnt = ((row['cnt'] as num?) ?? 0).toInt();
      final amt = ((row['amount'] as num?) ?? 0).toInt();
      if (channel.toUpperCase().contains('QRIS')) {
        qrisCount += cnt;
        qrisAmount += amt;
      } else {
        vaCount += cnt;
        vaAmount += amt;
        vaByBankCounts[channel] = (vaByBankCounts[channel] ?? 0) + cnt;
      }
    }

    // 5. Upcoming due / overdue unpaid invoices (closest due dates first)
    final dueRows = await db.query(
      'invoices',
      where: "status != 'paid'",
      orderBy: 'due_date ASC, total_amount DESC',
      limit: 8,
    );

    return DashboardSummary(
      period: period,
      unitCounts: unitCounts,
      totalBilledAmount: ((kRow['billed_amount'] as num?) ?? 0).toInt(),
      totalBilledCount: ((kRow['billed_count'] as num?) ?? 0).toInt(),
      totalPaidAmount: ((kRow['paid_amount'] as num?) ?? 0).toInt(),
      totalPaidCount: ((kRow['paid_count'] as num?) ?? 0).toInt(),
      unpaidAmount: ((kRow['unpaid_amount'] as num?) ?? 0).toInt(),
      pendingCount: ((kRow['pending_count'] as num?) ?? 0).toInt(),
      overdueCount: ((kRow['overdue_count'] as num?) ?? 0).toInt(),
      monthlyRevenue: monthlyRevenue,
      channelBreakdown: PaymentChannelBreakdown(
        qrisCount: qrisCount,
        qrisAmount: qrisAmount,
        vaCount: vaCount,
        vaAmount: vaAmount,
        vaByBankCounts: vaByBankCounts,
      ),
      upcomingDueInvoices: dueRows.map(Invoice.fromMap).toList(),
    );
  }
}
