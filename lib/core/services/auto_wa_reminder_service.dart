import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../features/auth/domain/app_user.dart';
import '../../features/invoices/domain/invoice.dart';
import '../../features/settings/domain/app_settings.dart';
import '../../features/settings/domain/audit_log_repository.dart';
import '../../features/units/domain/apartment_unit.dart';
import '../database/app_database.dart';
import '../utils/formatters.dart';
import 'notification_service.dart';

class WaReminderTarget {
  const WaReminderTarget({
    required this.id,
    required this.unitId,
    required this.unitNumber,
    required this.tower,
    required this.floor,
    required this.tenantName,
    required this.tenantPhone,
    required this.period,
    required this.baseRent,
    required this.lateFee,
    required this.totalAmount,
    required this.dueDate,
    required this.daysUntilDue,
    required this.message,
    required this.alreadyReminded,
    this.invoice,
    this.unit,
  });

  final String id;
  final String unitId;
  final String unitNumber;
  final String tower;
  final int floor;
  final String tenantName;
  final String tenantPhone;
  final String period;
  final int baseRent;
  final int lateFee;
  final int totalAmount;
  final DateTime dueDate;
  final int daysUntilDue;
  final String message;
  final bool alreadyReminded;
  final Invoice? invoice;
  final ApartmentUnit? unit;

  bool get isFromInvoice => invoice != null;
  String get dueDateIso => AppFormatters.isoDate(dueDate);
}

class AutoWaRunSummary {
  const AutoWaRunSummary({
    required this.dueTargets,
    required this.autoSentCount,
    required this.failedCount,
    required this.usedAutomatedGateway,
    this.errorDetails = const [],
  });

  final List<WaReminderTarget> dueTargets;
  final int autoSentCount;
  final int failedCount;
  final bool usedAutomatedGateway;
  final List<String> errorDetails;

  int get pendingCount => dueTargets.where((t) => !t.alreadyReminded).length;
}

/// Orchestrates H-2 (2 days before due date) automatic WhatsApp billing
/// reminders from PT Sahabat Sakinah Amanah across invoices and occupied units,
/// plus coordinates native Android background JobScheduler & notifications.
class AutoWaReminderService {
  AutoWaReminderService({
    required this._appDatabase,
    required this._notificationService,
    required this._auditLogRepository,
    MethodChannel? methodChannel,
  }) : _channel =
           methodChannel ??
           const MethodChannel('com.apartrent.management/wa_reminder');

  final AppDatabase _appDatabase;
  final NotificationService _notificationService;
  final AuditLogRepository _auditLogRepository;
  final MethodChannel _channel;

  /// Finds unpaid invoices and occupied units whose due date is exactly
  /// [settings.autoWaDaysBefore] days from [referenceNow] (default: 2 days).
  Future<List<WaReminderTarget>> findDueTargets({
    required AppSettings settings,
    DateTime? referenceNow,
    bool includeAlreadyReminded = false,
  }) async {
    final now = referenceNow ?? DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);
    final daysBefore = settings.autoWaDaysBefore.clamp(1, 14);
    final targetDueDate = todayOnly.add(Duration(days: daysBefore));
    final targetIsoDate = AppFormatters.isoDate(targetDueDate);
    final targetPeriod = AppFormatters.periodFromDate(targetDueDate);

    final db = await _appDatabase.database;
    final targets = <WaReminderTarget>[];
    final coveredUnitIds = <String>{};

    // 1. Check unpaid invoices whose due_date matches YYYY-MM-DD of (today + daysBefore)
    final invoiceRows = await db.query(
      'invoices',
      where: "status != 'paid' AND substr(due_date, 1, 10) = ?",
      whereArgs: [targetIsoDate],
      orderBy: 'tower_snapshot ASC, unit_number_snapshot ASC',
    );

    for (final row in invoiceRows) {
      final inv = Invoice.fromMap(row);
      coveredUnitIds.add(inv.unitId);

      final normalizedPhone = AppFormatters.normalizeIndonesianPhone(
        inv.tenantPhone,
      );
      if (normalizedPhone.isEmpty) continue;

      final alreadySent = inv.autoWaRemindedAt != null;
      if (!includeAlreadyReminded && alreadySent) continue;

      final msg = _notificationService.buildInvoiceMessage(
        inv,
        companyName: settings.effectiveCompanyName,
        daysUntilDue: daysBefore,
      );

      targets.add(
        WaReminderTarget(
          id: inv.id,
          unitId: inv.unitId,
          unitNumber: inv.unitNumber,
          tower: inv.tower,
          floor: inv.floor,
          tenantName: inv.tenantName,
          tenantPhone: inv.tenantPhone,
          period: inv.period,
          baseRent: inv.baseRent,
          lateFee: inv.lateFee,
          totalAmount: inv.totalAmount,
          dueDate: inv.dueDate,
          daysUntilDue: daysBefore,
          message: msg,
          alreadyReminded: alreadySent,
          invoice: inv,
        ),
      );
    }

    // 2. Also check occupied units with matching payment_due_date (even if no invoice generated yet)
    final unitRows = await db.query(
      'units',
      where: "status = 'occupied' AND payment_due_date IS NOT NULL AND substr(payment_due_date, 1, 10) = ?",
      whereArgs: [targetIsoDate],
      orderBy: 'tower ASC, floor ASC, unit_number ASC',
    );

    for (final row in unitRows) {
      final unit = ApartmentUnit.fromMap(row);
      if (coveredUnitIds.contains(unit.id)) continue;

      final normalizedPhone = AppFormatters.normalizeIndonesianPhone(
        unit.tenantPhone,
      );
      if (normalizedPhone.isEmpty) continue;

      // Skip if tenant already paid for this due month/year cycle
      final paid = unit.lastPaymentDate;
      if (paid != null &&
          paid.year == targetDueDate.year &&
          paid.month == targetDueDate.month) {
        continue;
      }

      // Also skip if a paid invoice already exists for this unit & period
      final paidInvRows = await db.query(
        'invoices',
        columns: ['id'],
        where: "unit_id = ? AND period = ? AND status = 'paid'",
        whereArgs: [unit.id, targetPeriod],
        limit: 1,
      );
      if (paidInvRows.isNotEmpty) continue;

      final alreadySent = unit.lastAutoWaDueDate == targetIsoDate;
      if (!includeAlreadyReminded && alreadySent) continue;

      final msg = _notificationService.buildUnitReminderMessage(
        unit,
        dueDate: targetDueDate,
        companyName: settings.effectiveCompanyName,
        daysUntilDue: daysBefore,
      );

      targets.add(
        WaReminderTarget(
          id: 'unit:${unit.id}',
          unitId: unit.id,
          unitNumber: unit.unitNumber,
          tower: unit.tower,
          floor: unit.floor,
          tenantName: unit.tenantName,
          tenantPhone: unit.tenantPhone,
          period: targetPeriod,
          baseRent: unit.monthlyRent,
          lateFee: 0,
          totalAmount: unit.monthlyRent,
          dueDate: targetDueDate,
          daysUntilDue: daysBefore,
          message: msg,
          alreadyReminded: alreadySent,
          unit: unit,
        ),
      );
    }

    return targets;
  }

  Future<void> markTargetReminded(
    WaReminderTarget target, {
    required String channel,
    DateTime? sentAt,
  }) async {
    final now = sentAt ?? DateTime.now();
    final nowIso = now.toIso8601String();
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      if (target.invoice != null) {
        await txn.update(
          'invoices',
          {
            'auto_wa_reminded_at': nowIso,
            'last_sent_at': nowIso,
            'last_sent_channel': channel,
            'updated_at': nowIso,
          },
          where: 'id = ?',
          whereArgs: [target.invoice!.id],
        );
      }
      await txn.update(
        'units',
        {'last_auto_wa_due_date': target.dueDateIso, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [target.unitId],
      );
    });
  }

  /// Sends a single H-2 reminder immediately (via Gateway API if configured,
  /// otherwise via WhatsApp app `wa.me` deep link) and marks it dispatched.
  Future<NotificationResult> sendSingleTarget({
    required WaReminderTarget target,
    required AppSettings settings,
    AppUser? actor,
    String? customMessage,
    bool forceWhatsAppApp = false,
  }) async {
    final body = customMessage ?? target.message;
    final NotificationResult result;

    if (!forceWhatsAppApp && settings.hasAutomatedWaGateway) {
      result = await _notificationService.sendViaWhatsAppGateway(
        phone: target.tenantPhone,
        message: body,
        settings: settings,
        referenceId: target.id,
      );
    } else {
      result = await _notificationService.sendRawWhatsApp(
        phone: target.tenantPhone,
        message: body,
      );
    }

    if (result.success) {
      await markTargetReminded(target, channel: result.channel);
      if (actor != null) {
        await _auditLogRepository.record(
          actor: actor,
          action: 'AUTO_WA_H2_SENT',
          entityType: target.isFromInvoice ? 'invoice' : 'unit',
          entityId: target.id,
          details:
              'Pengingat WA H-${target.daysUntilDue} (${settings.effectiveCompanyName}) ke ${target.tenantName} (Unit ${target.unitNumber}, ${target.tenantPhone}) via ${result.channel}.',
        );
      }
    }

    return result;
  }

  /// Runs the automatic H-2 check & dispatch cycle:
  /// - If a WhatsApp Gateway API (Fonnte / Custom API) is configured, sends all
  ///   pending H-2 reminders automatically and posts a summary notification.
  /// - Otherwise returns all pending H-2 targets and posts a local Android
  ///   notification so Admin can send them in 1 tap via WhatsApp.
  Future<AutoWaRunSummary> runAutomaticCheckAndDispatch({
    required AppSettings settings,
    AppUser? actor,
    DateTime? referenceNow,
    bool notifyAndroidSystem = true,
  }) async {
    if (!settings.autoWaEnabled) {
      return const AutoWaRunSummary(
        dueTargets: [],
        autoSentCount: 0,
        failedCount: 0,
        usedAutomatedGateway: false,
      );
    }

    final pending = await findDueTargets(
      settings: settings,
      referenceNow: referenceNow,
      includeAlreadyReminded: false,
    );

    if (pending.isEmpty) {
      return AutoWaRunSummary(
        dueTargets: const [],
        autoSentCount: 0,
        failedCount: 0,
        usedAutomatedGateway: settings.hasAutomatedWaGateway,
      );
    }

    if (settings.hasAutomatedWaGateway) {
      var sentCount = 0;
      var failedCount = 0;
      final errors = <String>[];

      for (final target in pending) {
        try {
          final res = await sendSingleTarget(
            target: target,
            settings: settings,
            actor: actor,
          );
          if (res.success) {
            sentCount++;
          } else {
            failedCount++;
            errors.add('Unit ${target.unitNumber}: ${res.message}');
          }
        } catch (e) {
          failedCount++;
          errors.add('Unit ${target.unitNumber}: $e');
        }
      }

      if (notifyAndroidSystem && sentCount > 0) {
        await showNativeReminderNotification(
          title:
              '${settings.effectiveCompanyName} — Tagih WA H-${settings.autoWaDaysBefore}',
          body:
              '$sentCount pengingat sewa H-${settings.autoWaDaysBefore} berhasil dikirim otomatis ke WhatsApp penyewa.',
        );
      }

      final remaining = await findDueTargets(
        settings: settings,
        referenceNow: referenceNow,
        includeAlreadyReminded: true,
      );
      return AutoWaRunSummary(
        dueTargets: remaining,
        autoSentCount: sentCount,
        failedCount: failedCount,
        usedAutomatedGateway: true,
        errorDetails: errors,
      );
    }

    // Mode WhatsApp HP (tanpa Gateway API): kirim notifikasi HP & sediakan antrean kirim 1-ketuk
    if (notifyAndroidSystem) {
      final unitsPreview = pending.take(3).map((t) => t.unitNumber).join(', ');
      final moreSuffix = pending.length > 3
          ? ' (+${pending.length - 3} unit lainnya)'
          : '';
      await showNativeReminderNotification(
        title:
            '${settings.effectiveCompanyName} • Tagihan Jatuh Tempo H-${settings.autoWaDaysBefore}',
        body:
            '${pending.length} penyewa jatuh tempo ${settings.autoWaDaysBefore} hari lagi ($unitsPreview$moreSuffix). Ketuk untuk kirim WA otomatis.',
      );
    }

    return AutoWaRunSummary(
      dueTargets: pending,
      autoSentCount: 0,
      failedCount: 0,
      usedAutomatedGateway: false,
    );
  }

  /// Registers or updates the native Android background JobScheduler task.
  Future<void> syncNativeBackgroundScheduler(AppSettings settings) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('syncWaReminderSchedule', {
        'enabled': settings.autoWaEnabled,
        'daysBefore': settings.autoWaDaysBefore,
        'sendHour': settings.autoWaSendHour,
      });
    } catch (_) {
      // Ignore gracefully when running outside Android host (e.g. tests)
    }
  }

  Future<void> showNativeReminderNotification({
    required String title,
    required String body,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('showWaReminderNotification', {
        'title': title,
        'body': body,
      });
    } catch (_) {
      // Ignore gracefully outside Android host
    }
  }

  Future<bool> consumeOpenWaQueueIntent() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'consumeOpenWaQueueIntent',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}
