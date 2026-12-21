import '../../../core/constants/app_constants.dart';

class AppSettings {
  const AppSettings({
    required this.midtransServerKey,
    required this.midtransClientKey,
    required this.midtransWebhookUrl,
    required this.midtransIsProduction,
    required this.defaultLateFee,
    required this.defaultDueDay,
    required this.apiBaseUrl,
    required this.updatedAt,
  });

  final String midtransServerKey;
  final String midtransClientKey;
  final String midtransWebhookUrl;
  final bool midtransIsProduction;
  final int defaultLateFee;
  final int defaultDueDay;
  final String apiBaseUrl;
  final DateTime updatedAt;

  bool get hasMidtransCredentials => midtransServerKey.trim().isNotEmpty;

  String get midtransBaseUrl => midtransIsProduction
      ? 'https://api.midtrans.com'
      : 'https://api.sandbox.midtrans.com';

  String get midtransModeLabel => midtransIsProduction ? 'Produksi' : 'Sandbox';

  factory AppSettings.defaults() {
    return AppSettings(
      midtransServerKey: '',
      midtransClientKey: '',
      midtransWebhookUrl: 'https://api.apartrent.local/webhooks/midtrans',
      midtransIsProduction: false,
      defaultLateFee: AppConstants.defaultLateFee,
      defaultDueDay: AppConstants.defaultDueDay,
      apiBaseUrl: '',
      updatedAt: DateTime.now(),
    );
  }

  AppSettings copyWith({
    String? midtransServerKey,
    String? midtransClientKey,
    String? midtransWebhookUrl,
    bool? midtransIsProduction,
    int? defaultLateFee,
    int? defaultDueDay,
    String? apiBaseUrl,
    DateTime? updatedAt,
  }) {
    return AppSettings(
      midtransServerKey: midtransServerKey ?? this.midtransServerKey,
      midtransClientKey: midtransClientKey ?? this.midtransClientKey,
      midtransWebhookUrl: midtransWebhookUrl ?? this.midtransWebhookUrl,
      midtransIsProduction: midtransIsProduction ?? this.midtransIsProduction,
      defaultLateFee: defaultLateFee ?? this.defaultLateFee,
      defaultDueDay: defaultDueDay ?? this.defaultDueDay,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': 1,
      'midtrans_server_key': midtransServerKey,
      'midtrans_client_key': midtransClientKey,
      'midtrans_webhook_url': midtransWebhookUrl,
      'midtrans_is_production': midtransIsProduction ? 1 : 0,
      'default_late_fee': defaultLateFee,
      'default_due_day': defaultDueDay,
      'api_base_url': apiBaseUrl,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory AppSettings.fromMap(Map<String, Object?> map) {
    return AppSettings(
      midtransServerKey: (map['midtrans_server_key'] as String?) ?? '',
      midtransClientKey: (map['midtrans_client_key'] as String?) ?? '',
      midtransWebhookUrl:
          (map['midtrans_webhook_url'] as String?) ??
          'https://api.apartrent.local/webhooks/midtrans',
      midtransIsProduction: ((map['midtrans_is_production'] as num?) ?? 0) == 1,
      defaultLateFee:
          ((map['default_late_fee'] as num?) ?? AppConstants.defaultLateFee)
              .toInt(),
      defaultDueDay:
          ((map['default_due_day'] as num?) ?? AppConstants.defaultDueDay)
              .toInt(),
      apiBaseUrl: (map['api_base_url'] as String?) ?? '',
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
