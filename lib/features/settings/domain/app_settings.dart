import '../../../core/constants/app_constants.dart';

enum WaGatewayProvider {
  waLink('wa_link', 'WhatsApp HP (Otomatis Antrean + Notifikasi)'),
  fonnte('fonnte', 'Fonnte API (Kirim Otomatis Penuh)'),
  customWebhook('custom_webhook', 'Custom WA Business / REST API');

  const WaGatewayProvider(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static WaGatewayProvider fromDb(String? value) {
    return WaGatewayProvider.values.firstWhere(
      (p) => p.dbValue == value,
      orElse: () => WaGatewayProvider.waLink,
    );
  }
}

class AppSettings {
  const AppSettings({
    required this.midtransServerKey,
    required this.midtransClientKey,
    required this.midtransWebhookUrl,
    required this.midtransIsProduction,
    required this.defaultLateFee,
    required this.defaultDueDay,
    required this.apiBaseUrl,
    this.autoWaEnabled = true,
    this.autoWaDaysBefore = AppConstants.defaultAutoWaDaysBefore,
    this.autoWaSendHour = AppConstants.defaultAutoWaSendHour,
    this.autoWaCompanyName = AppConstants.defaultCompanyName,
    this.waGatewayProvider = WaGatewayProvider.waLink,
    this.waGatewayUrl = '',
    this.waGatewayToken = '',
    required this.updatedAt,
  });

  final String midtransServerKey;
  final String midtransClientKey;
  final String midtransWebhookUrl;
  final bool midtransIsProduction;
  final int defaultLateFee;
  final int defaultDueDay;
  final String apiBaseUrl;

  // Auto WhatsApp H-2 Billing Settings
  final bool autoWaEnabled;
  final int autoWaDaysBefore;
  final int autoWaSendHour;
  final String autoWaCompanyName;
  final WaGatewayProvider waGatewayProvider;
  final String waGatewayUrl;
  final String waGatewayToken;

  final DateTime updatedAt;

  bool get hasMidtransCredentials => midtransServerKey.trim().isNotEmpty;

  String get midtransBaseUrl => midtransIsProduction
      ? 'https://api.midtrans.com'
      : 'https://api.sandbox.midtrans.com';

  String get midtransModeLabel => midtransIsProduction ? 'Produksi' : 'Sandbox';

  String get effectiveCompanyName => autoWaCompanyName.trim().isNotEmpty
      ? autoWaCompanyName.trim()
      : AppConstants.defaultCompanyName;

  /// True when an HTTP WhatsApp Gateway (Fonnte or Custom API) is fully configured
  /// for zero-touch background WhatsApp dispatch.
  bool get hasAutomatedWaGateway {
    if (waGatewayProvider == WaGatewayProvider.fonnte) {
      return waGatewayToken.trim().isNotEmpty;
    }
    if (waGatewayProvider == WaGatewayProvider.customWebhook) {
      return waGatewayUrl.trim().isNotEmpty;
    }
    return false;
  }

  String get effectiveWaGatewayEndpoint {
    if (waGatewayProvider == WaGatewayProvider.fonnte) {
      return waGatewayUrl.trim().isNotEmpty
          ? waGatewayUrl.trim()
          : 'https://api.fonnte.com/send';
    }
    return waGatewayUrl.trim();
  }

  factory AppSettings.defaults() {
    return AppSettings(
      midtransServerKey: '',
      midtransClientKey: '',
      midtransWebhookUrl: 'https://api.apartrent.local/webhooks/midtrans',
      midtransIsProduction: false,
      defaultLateFee: AppConstants.defaultLateFee,
      defaultDueDay: AppConstants.defaultDueDay,
      apiBaseUrl: '',
      autoWaEnabled: true,
      autoWaDaysBefore: AppConstants.defaultAutoWaDaysBefore,
      autoWaSendHour: AppConstants.defaultAutoWaSendHour,
      autoWaCompanyName: AppConstants.defaultCompanyName,
      waGatewayProvider: WaGatewayProvider.waLink,
      waGatewayUrl: '',
      waGatewayToken: '',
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
    bool? autoWaEnabled,
    int? autoWaDaysBefore,
    int? autoWaSendHour,
    String? autoWaCompanyName,
    WaGatewayProvider? waGatewayProvider,
    String? waGatewayUrl,
    String? waGatewayToken,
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
      autoWaEnabled: autoWaEnabled ?? this.autoWaEnabled,
      autoWaDaysBefore: autoWaDaysBefore ?? this.autoWaDaysBefore,
      autoWaSendHour: autoWaSendHour ?? this.autoWaSendHour,
      autoWaCompanyName: autoWaCompanyName ?? this.autoWaCompanyName,
      waGatewayProvider: waGatewayProvider ?? this.waGatewayProvider,
      waGatewayUrl: waGatewayUrl ?? this.waGatewayUrl,
      waGatewayToken: waGatewayToken ?? this.waGatewayToken,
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
      'auto_wa_enabled': autoWaEnabled ? 1 : 0,
      'auto_wa_days_before': autoWaDaysBefore,
      'auto_wa_send_hour': autoWaSendHour,
      'auto_wa_company_name': autoWaCompanyName,
      'wa_gateway_provider': waGatewayProvider.dbValue,
      'wa_gateway_url': waGatewayUrl,
      'wa_gateway_token': waGatewayToken,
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
      autoWaEnabled: ((map['auto_wa_enabled'] as num?) ?? 1) == 1,
      autoWaDaysBefore:
          ((map['auto_wa_days_before'] as num?) ??
                  AppConstants.defaultAutoWaDaysBefore)
              .toInt(),
      autoWaSendHour:
          ((map['auto_wa_send_hour'] as num?) ??
                  AppConstants.defaultAutoWaSendHour)
              .toInt(),
      autoWaCompanyName:
          (map['auto_wa_company_name'] as String?)?.trim().isNotEmpty == true
          ? (map['auto_wa_company_name']! as String)
          : AppConstants.defaultCompanyName,
      waGatewayProvider: WaGatewayProvider.fromDb(
        map['wa_gateway_provider'] as String?,
      ),
      waGatewayUrl: (map['wa_gateway_url'] as String?) ?? '',
      waGatewayToken: (map['wa_gateway_token'] as String?) ?? '',
      updatedAt:
          DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
