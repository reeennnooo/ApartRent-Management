enum InvoiceStatus {
  pending('pending', 'Menunggu'),
  overdue('overdue', 'Terlambat'),
  paid('paid', 'Lunas');

  const InvoiceStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static InvoiceStatus fromDb(String value) {
    return InvoiceStatus.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => InvoiceStatus.pending,
    );
  }
}

class Invoice {
  const Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.unitId,
    required this.unitNumber,
    required this.tower,
    required this.floor,
    required this.tenantName,
    required this.tenantPhone,
    required this.tenantEmail,
    required this.period,
    required this.baseRent,
    required this.lateFee,
    required this.totalAmount,
    required this.dueDate,
    required this.status,
    this.midtransOrderId,
    this.midtransTransactionId,
    this.paymentChannel,
    this.vaBank,
    this.vaNumber,
    this.qrisPayload,
    this.qrisExpiresAt,
    this.receiptNumber,
    this.paidAt,
    this.lastSentAt,
    this.lastSentChannel,
    this.autoWaRemindedAt,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String invoiceNumber;
  final String unitId;
  final String unitNumber;
  final String tower;
  final int floor;
  final String tenantName;
  final String tenantPhone;
  final String tenantEmail;

  /// Period formatted as YYYY-MM.
  final String period;

  /// Monthly rent ONLY: baseRent + optional lateFee (no IPL/utilities).
  final int baseRent;
  final int lateFee;
  final int totalAmount;

  final DateTime dueDate;
  final InvoiceStatus status;

  final String? midtransOrderId;
  final String? midtransTransactionId;

  /// E.g., 'QRIS', 'VA BCA', 'VA Mandiri', 'VA BNI', 'VA BRI'
  final String? paymentChannel;
  final String? vaBank;
  final String? vaNumber;
  final String? qrisPayload;
  final DateTime? qrisExpiresAt;
  final String? receiptNumber;
  final DateTime? paidAt;
  final DateTime? lastSentAt;
  final String? lastSentChannel;
  final DateTime? autoWaRemindedAt;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPaid => status == InvoiceStatus.paid;

  /// Returns effective status taking dueDate into account when not paid.
  InvoiceStatus get effectiveStatus {
    if (status == InvoiceStatus.paid) return InvoiceStatus.paid;
    final today = DateTime.now();
    final todayDateOnly = DateTime(today.year, today.month, today.day);
    final dueDateOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
    if (dueDateOnly.isBefore(todayDateOnly) ||
        status == InvoiceStatus.overdue) {
      return InvoiceStatus.overdue;
    }
    return InvoiceStatus.pending;
  }

  Invoice copyWith({
    String? unitNumber,
    String? tower,
    int? floor,
    String? tenantName,
    String? tenantPhone,
    String? tenantEmail,
    int? baseRent,
    int? lateFee,
    int? totalAmount,
    DateTime? dueDate,
    InvoiceStatus? status,
    String? midtransOrderId,
    String? midtransTransactionId,
    String? paymentChannel,
    String? vaBank,
    String? vaNumber,
    String? qrisPayload,
    DateTime? qrisExpiresAt,
    String? receiptNumber,
    DateTime? paidAt,
    DateTime? lastSentAt,
    String? lastSentChannel,
    DateTime? autoWaRemindedAt,
    String? notes,
    DateTime? updatedAt,
  }) {
    final newBase = baseRent ?? this.baseRent;
    final newLate = lateFee ?? this.lateFee;
    return Invoice(
      id: id,
      invoiceNumber: invoiceNumber,
      unitId: unitId,
      unitNumber: unitNumber ?? this.unitNumber,
      tower: tower ?? this.tower,
      floor: floor ?? this.floor,
      tenantName: tenantName ?? this.tenantName,
      tenantPhone: tenantPhone ?? this.tenantPhone,
      tenantEmail: tenantEmail ?? this.tenantEmail,
      period: period,
      baseRent: newBase,
      lateFee: newLate,
      totalAmount: totalAmount ?? (newBase + newLate),
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      midtransOrderId: midtransOrderId ?? this.midtransOrderId,
      midtransTransactionId:
          midtransTransactionId ?? this.midtransTransactionId,
      paymentChannel: paymentChannel ?? this.paymentChannel,
      vaBank: vaBank ?? this.vaBank,
      vaNumber: vaNumber ?? this.vaNumber,
      qrisPayload: qrisPayload ?? this.qrisPayload,
      qrisExpiresAt: qrisExpiresAt ?? this.qrisExpiresAt,
      receiptNumber: receiptNumber ?? this.receiptNumber,
      paidAt: paidAt ?? this.paidAt,
      lastSentAt: lastSentAt ?? this.lastSentAt,
      lastSentChannel: lastSentChannel ?? this.lastSentChannel,
      autoWaRemindedAt: autoWaRemindedAt ?? this.autoWaRemindedAt,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'invoice_number': invoiceNumber,
      'unit_id': unitId,
      'unit_number_snapshot': unitNumber,
      'tower_snapshot': tower,
      'floor_snapshot': floor,
      'tenant_name_snapshot': tenantName,
      'tenant_phone_snapshot': tenantPhone,
      'tenant_email_snapshot': tenantEmail,
      'period': period,
      'base_rent': baseRent,
      'late_fee': lateFee,
      'total_amount': totalAmount,
      'due_date': dueDate.toIso8601String(),
      'status': status.dbValue,
      'midtrans_order_id': midtransOrderId,
      'midtrans_transaction_id': midtransTransactionId,
      'payment_channel': paymentChannel,
      'va_bank': vaBank,
      'va_number': vaNumber,
      'qris_payload': qrisPayload,
      'qris_expires_at': qrisExpiresAt?.toIso8601String(),
      'receipt_number': receiptNumber,
      'paid_at': paidAt?.toIso8601String(),
      'last_sent_at': lastSentAt?.toIso8601String(),
      'last_sent_channel': lastSentChannel,
      'auto_wa_reminded_at': autoWaRemindedAt?.toIso8601String(),
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory Invoice.fromMap(Map<String, Object?> map) {
    return Invoice(
      id: map['id']! as String,
      invoiceNumber: map['invoice_number']! as String,
      unitId: map['unit_id']! as String,
      unitNumber: map['unit_number_snapshot']! as String,
      tower: map['tower_snapshot']! as String,
      floor: ((map['floor_snapshot'] as num?) ?? 1).toInt(),
      tenantName: (map['tenant_name_snapshot'] as String?) ?? '',
      tenantPhone: (map['tenant_phone_snapshot'] as String?) ?? '',
      tenantEmail: (map['tenant_email_snapshot'] as String?) ?? '',
      period: map['period']! as String,
      baseRent: (map['base_rent'] as num).toInt(),
      lateFee: (map['late_fee'] as num).toInt(),
      totalAmount: (map['total_amount'] as num).toInt(),
      dueDate:
          DateTime.tryParse((map['due_date'] as String?) ?? '') ??
          DateTime.now(),
      status: InvoiceStatus.fromDb(map['status']! as String),
      midtransOrderId: map['midtrans_order_id'] as String?,
      midtransTransactionId: map['midtrans_transaction_id'] as String?,
      paymentChannel: map['payment_channel'] as String?,
      vaBank: map['va_bank'] as String?,
      vaNumber: map['va_number'] as String?,
      qrisPayload: map['qris_payload'] as String?,
      qrisExpiresAt: map['qris_expires_at'] != null
          ? DateTime.tryParse(map['qris_expires_at']! as String)
          : null,
      receiptNumber: map['receipt_number'] as String?,
      paidAt: map['paid_at'] != null
          ? DateTime.tryParse(map['paid_at']! as String)
          : null,
      lastSentAt: map['last_sent_at'] != null
          ? DateTime.tryParse(map['last_sent_at']! as String)
          : null,
      lastSentChannel: map['last_sent_channel'] as String?,
      autoWaRemindedAt: map['auto_wa_reminded_at'] != null
          ? DateTime.tryParse(map['auto_wa_reminded_at']! as String)
          : null,
      notes: map['notes'] as String?,
      createdAt:
          DateTime.tryParse((map['created_at'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class PaginatedInvoices {
  const PaginatedInvoices({
    required this.items,
    required this.totalCount,
    required this.page,
    required this.pageSize,
  });

  final List<Invoice> items;
  final int totalCount;
  final int page;
  final int pageSize;

  int get totalPages =>
      totalCount == 0 ? 1 : ((totalCount - 1) ~/ pageSize) + 1;
  bool get hasPrevious => page > 1;
  bool get hasNext => page < totalPages;
}
