import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/rbac_guard.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../invoices/presentation/wa_h2_queue_sheet.dart';
import '../../update/presentation/update_controller.dart';
import '../../update/presentation/update_dialog.dart';
import '../domain/app_settings.dart';
import '../domain/audit_log.dart';
import 'account_edit_dialog.dart';
import 'settings_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _serverKeyCtrl = TextEditingController();
  final _clientKeyCtrl = TextEditingController();
  final _webhookUrlCtrl = TextEditingController();
  final _apiBaseUrlCtrl = TextEditingController();
  final _lateFeeCtrl = TextEditingController();
  final _dueDayCtrl = TextEditingController();
  final _auditSearchCtrl = TextEditingController();

  // Auto WhatsApp H-2 Controllers
  final _waCompanyNameCtrl = TextEditingController();
  final _waDaysBeforeCtrl = TextEditingController();
  final _waSendHourCtrl = TextEditingController();
  final _waGatewayUrlCtrl = TextEditingController();
  final _waGatewayTokenCtrl = TextEditingController();

  bool _isProduction = false;
  bool _obscureServerKey = true;
  bool _autoWaEnabled = true;
  WaGatewayProvider _waGatewayProvider = WaGatewayProvider.waLink;
  bool _obscureWaToken = true;
  bool _initializedForm = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _serverKeyCtrl.dispose();
    _clientKeyCtrl.dispose();
    _webhookUrlCtrl.dispose();
    _apiBaseUrlCtrl.dispose();
    _lateFeeCtrl.dispose();
    _dueDayCtrl.dispose();
    _auditSearchCtrl.dispose();
    _waCompanyNameCtrl.dispose();
    _waDaysBeforeCtrl.dispose();
    _waSendHourCtrl.dispose();
    _waGatewayUrlCtrl.dispose();
    _waGatewayTokenCtrl.dispose();
    super.dispose();
  }

  void _populateForm(AppSettings settings) {
    if (_initializedForm) return;
    _serverKeyCtrl.text = settings.midtransServerKey;
    _clientKeyCtrl.text = settings.midtransClientKey;
    _webhookUrlCtrl.text = settings.midtransWebhookUrl;
    _apiBaseUrlCtrl.text = settings.apiBaseUrl;
    _lateFeeCtrl.text = '${settings.defaultLateFee}';
    _dueDayCtrl.text = '${settings.defaultDueDay}';
    _isProduction = settings.midtransIsProduction;

    _autoWaEnabled = settings.autoWaEnabled;
    _waCompanyNameCtrl.text = settings.effectiveCompanyName;
    _waDaysBeforeCtrl.text = '${settings.autoWaDaysBefore}';
    _waSendHourCtrl.text = '${settings.autoWaSendHour}';
    _waGatewayProvider = settings.waGatewayProvider;
    _waGatewayUrlCtrl.text = settings.waGatewayUrl;
    _waGatewayTokenCtrl.text = settings.waGatewayToken;

    _initializedForm = true;
  }

  Future<void> _openWaH2Queue() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const WaH2ReminderQueueSheet(),
    );
  }

  Future<void> _saveSettings(AppSettings current) async {
    setState(() => _isSaving = true);
    try {
      final dueDay = (int.tryParse(_dueDayCtrl.text.trim()) ?? 10).clamp(1, 28);
      final lateFee = AppFormatters.parseRupiahInput(_lateFeeCtrl.text);
      final waDaysBefore =
          (int.tryParse(_waDaysBeforeCtrl.text.trim()) ??
                  AppConstants.defaultAutoWaDaysBefore)
              .clamp(1, 14);
      final waSendHour =
          (int.tryParse(_waSendHourCtrl.text.trim()) ??
                  AppConstants.defaultAutoWaSendHour)
              .clamp(0, 23);
      final waCompanyName = _waCompanyNameCtrl.text.trim().isNotEmpty
          ? _waCompanyNameCtrl.text.trim()
          : AppConstants.defaultCompanyName;

      final updated = current.copyWith(
        midtransServerKey: _serverKeyCtrl.text.trim(),
        midtransClientKey: _clientKeyCtrl.text.trim(),
        midtransWebhookUrl: _webhookUrlCtrl.text.trim(),
        midtransIsProduction: _isProduction,
        defaultLateFee: lateFee,
        defaultDueDay: dueDay,
        apiBaseUrl: _apiBaseUrlCtrl.text.trim(),
        autoWaEnabled: _autoWaEnabled,
        autoWaDaysBefore: waDaysBefore,
        autoWaSendHour: waSendHour,
        autoWaCompanyName: waCompanyName,
        waGatewayProvider: _waGatewayProvider,
        waGatewayUrl: _waGatewayUrlCtrl.text.trim(),
        waGatewayToken: _waGatewayTokenCtrl.text.trim(),
        updatedAt: DateTime.now(),
      );
      await ref.read(settingsActionControllerProvider).saveSettings(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Konfigurasi Tagih WA H-2, Midtrans & denda default berhasil disimpan.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _editAccount(AppUser target) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AccountEditDialog(user: target),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Akun ${target.role.label} diperbarui.')),
      );
    }
  }

  Future<void> _confirmResetData() async {
    final firstConfirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kosongkan Semua Data Operasional?'),
        content: const Text(
          'Tindakan ini akan menghapus SEMUA data Master Unit, Tagihan, Riwayat Pembayaran, dan Audit Log hingga kembali ke kondisi kosong bersih.\n\nAkun Admin dan konfigurasi Midtrans tetap dipertahankan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppConstants.statusOverdue,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ya, Kosongkan Data'),
          ),
        ],
      ),
    );
    if (firstConfirm != true || !mounted) return;

    try {
      await ref
          .read(settingsActionControllerProvider)
          .clearAllOperationalData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Seluruh data unit, tagihan, riwayat, dan audit log telah dikosongkan.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (!RbacGuard.canUser(user, AppPermission.accessSettings)) {
      return Scaffold(
        backgroundColor: AppConstants.softBackground,
        body: Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppConstants.surfaceWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppConstants.borderColor),
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_rounded,
                  size: 46,
                  color: AppConstants.statusOverdue,
                ),
                SizedBox(height: 12),
                Text(
                  'Akses Khusus Admin',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppConstants.navyHeader,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Silakan masuk menggunakan akun Admin untuk membuka Pengaturan Midtrans, Akun, dan Audit Log.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppConstants.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final settingsAsync = ref.watch(appSettingsProvider);
    final accountsAsync = ref.watch(managedAccountsProvider);
    final logsAsync = ref.watch(auditLogsProvider);

    return Scaffold(
      backgroundColor: AppConstants.softBackground,
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Gagal memuat pengaturan: $err')),
        data: (settings) {
          _populateForm(settings);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              // 1. Auto WhatsApp H-2 Billing Configuration Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: AppConstants.statusPaid.withValues(
                                alpha: 0.14,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.chat_rounded,
                              color: AppConstants.statusPaid,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tagih Otomatis WhatsApp (H-2)',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppConstants.navyHeader,
                                  ),
                                ),
                                Text(
                                  'Pengingat sopan dari PT Sahabat Sakinah Amanah 2 hari sebelum jatuh tempo',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppConstants.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Material(
                        color: AppConstants.softBackground,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(
                            color: AppConstants.borderColor,
                          ),
                        ),
                        child: SwitchListTile.adaptive(
                          dense: true,
                          value: _autoWaEnabled,
                          activeThumbColor: AppConstants.statusPaid,
                          title: const Text(
                            'Aktifkan Tagih WA Otomatis',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: const Text(
                            'Pengecekan otomatis setiap hari di latar belakang Android',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          onChanged: (val) {
                            setState(() => _autoWaEnabled = val);
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _waCompanyNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Perusahaan Pengirim Salam',
                          hintText: AppConstants.defaultCompanyName,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _waDaysBeforeCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Hari Sebelum Tempo',
                                prefixText: 'H-',
                                hintText: '2',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _waSendHourCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Jam Kirim (0–23)',
                                suffixText: ':00',
                                hintText: '9',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Mode Pengiriman WhatsApp',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppConstants.softBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppConstants.borderColor),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<WaGatewayProvider>(
                            value: _waGatewayProvider,
                            isExpanded: true,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppConstants.textPrimary,
                            ),
                            items: WaGatewayProvider.values
                                .map(
                                  (provider) =>
                                      DropdownMenuItem<WaGatewayProvider>(
                                        value: provider,
                                        child: Text(provider.label),
                                      ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _waGatewayProvider = val);
                              }
                            },
                          ),
                        ),
                      ),
                      if (_waGatewayProvider != WaGatewayProvider.waLink) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _waGatewayUrlCtrl,
                          decoration: InputDecoration(
                            labelText:
                                _waGatewayProvider == WaGatewayProvider.fonnte
                                ? 'Endpoint Fonnte (opsional)'
                                : 'URL Webhook / WA Business API',
                            hintText:
                                _waGatewayProvider == WaGatewayProvider.fonnte
                                ? 'https://api.fonnte.com/send'
                                : 'https://api.domain-anda.com/wa/send',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _waGatewayTokenCtrl,
                          obscureText: _obscureWaToken,
                          decoration: InputDecoration(
                            labelText:
                                _waGatewayProvider == WaGatewayProvider.fonnte
                                ? 'Token API Fonnte'
                                : 'Bearer Token / API Key (opsional)',
                            hintText:
                                _waGatewayProvider == WaGatewayProvider.fonnte
                                ? 'Masukkan token perangkat Fonnte'
                                : 'Masukkan token otorisasi API',
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureWaToken
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 19,
                              ),
                              onPressed: () {
                                setState(
                                  () => _obscureWaToken = !_obscureWaToken,
                                );
                              },
                            ),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Mode WhatsApp HP akan menampilkan notifikasi otomatis tepat H-2 jatuh tempo agar Anda cukup 1 ketuk untuk mengirim pesan sopan ke WA penyewa. Pilih Fonnte API atau Custom API bila ingin kirim otomatis penuh di latar belakang tanpa membuka aplikasi.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppConstants.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _isSaving
                                ? null
                                : () => _saveSettings(settings),
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded, size: 18),
                            label: const Text('Simpan Konfigurasi'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _openWaH2Queue,
                            icon: const Icon(
                              Icons.preview_rounded,
                              size: 18,
                              color: AppConstants.statusPaid,
                            ),
                            label: const Text('Antrean & Pratinjau WA H-2'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 2. Midtrans & Billing Configuration Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.credit_card_rounded,
                            color: AppConstants.navyPrimary,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Konfigurasi Midtrans (Core API / Snap)',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.navyHeader,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Mode Sandbox'),
                            icon: Icon(Icons.science_outlined, size: 17),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Mode Produksi'),
                            icon: Icon(Icons.verified_outlined, size: 17),
                          ),
                        ],
                        selected: {_isProduction},
                        onSelectionChanged: (set) {
                          setState(() => _isProduction = set.first);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _serverKeyCtrl,
                        obscureText: _obscureServerKey,
                        decoration: InputDecoration(
                          labelText: 'Midtrans Server Key',
                          hintText: 'SB-Mid-server-xxxxxxxx (Sandbox)',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureServerKey
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 19,
                            ),
                            onPressed: () {
                              setState(
                                () => _obscureServerKey = !_obscureServerKey,
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _clientKeyCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Midtrans Client Key',
                          hintText: 'SB-Mid-client-xxxxxxxx (Sandbox)',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _webhookUrlCtrl,
                        decoration: InputDecoration(
                          labelText: 'Webhook Notification URL',
                          hintText: 'https://domain-anda.com/webhooks/midtrans',
                          suffixIcon: IconButton(
                            tooltip: 'Salin URL Webhook',
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: _webhookUrlCtrl.text),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Webhook URL disalin.'),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),
                      const Text(
                        'Nominal Denda & Integrasi Backend',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.navyHeader,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _lateFeeCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Denda Default (Rp)',
                                prefixText: 'Rp ',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _dueDayCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Tgl Tempo',
                                hintText: '1–28',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _apiBaseUrlCtrl,
                        decoration: const InputDecoration(
                          labelText:
                              'REST API Base URL (Opsional / PostgreSQL)',
                          hintText: 'https://api.apartrent.anda/v1',
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _isSaving
                            ? null
                            : () => _saveSettings(settings),
                        icon: _isSaving
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_rounded, size: 18),
                        label: const Text('Simpan Konfigurasi'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 2. Account Management (Single Admin)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.manage_accounts_rounded,
                            color: AppConstants.navyPrimary,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Manajemen Akun Admin',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppConstants.navyHeader,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Nama, email login, dan PIN akun Admin tunggal dapat diubah kapan saja.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      accountsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(12),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (e, _) => Text('Gagal memuat akun: $e'),
                        data: (accounts) => Column(
                          children: accounts.map((acc) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: AppConstants.softBackground,
                                clipBehavior: Clip.antiAlias,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: const BorderSide(
                                    color: AppConstants.borderColor,
                                  ),
                                ),
                                child: ListTile(
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 17,
                                    backgroundColor: acc.isAdmin
                                        ? AppConstants.navyHeader
                                        : AppConstants.navyPrimary.withValues(
                                            alpha: 0.14,
                                          ),
                                    child: Icon(
                                      acc.isAdmin
                                          ? Icons.admin_panel_settings_rounded
                                          : Icons.badge_outlined,
                                      size: 17,
                                      color: acc.isAdmin
                                          ? Colors.white
                                          : AppConstants.navyPrimary,
                                    ),
                                  ),
                                  title: Text(
                                    acc.name,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${acc.role.label} • ${acc.email}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppConstants.textSecondary,
                                    ),
                                  ),
                                  trailing: OutlinedButton(
                                    onPressed: () => _editAccount(acc),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('Edit'),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 3. App Version & In-App Update Card
              _AppUpdateSettingsCard(),
              const SizedBox(height: 14),

              // 4. Danger Zone: Clear Data
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: AppConstants.statusOverdue.withValues(alpha: 0.45),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.delete_sweep_rounded,
                            color: AppConstants.statusOverdue,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Kosongkan Data Aplikasi',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.statusOverdue,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Menghapus seluruh Master Unit, Tagihan, Riwayat Lunas, dan Audit Log agar aplikasi kembali ke kondisi kosong bersih.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppConstants.statusOverdue,
                          side: const BorderSide(
                            color: AppConstants.statusOverdue,
                          ),
                        ),
                        onPressed: _confirmResetData,
                        icon: const Icon(Icons.warning_amber_rounded, size: 18),
                        label: const Text('Kosongkan Semua Data Operasional'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 4. Audit Log Table
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.fact_check_outlined,
                            color: AppConstants.navyPrimary,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Tabel Audit Log Aktivitas',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.navyHeader,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _auditSearchCtrl,
                        decoration: InputDecoration(
                          hintText: 'Cari aktor, aksi, atau detail log...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 19,
                          ),
                          suffixIcon: _auditSearchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _auditSearchCtrl.clear();
                                    ref
                                            .read(
                                              auditLogSearchProvider.notifier,
                                            )
                                            .state =
                                        '';
                                    setState(() {});
                                  },
                                )
                              : null,
                        ),
                        onChanged: (val) {
                          ref.read(auditLogSearchProvider.notifier).state = val;
                          setState(() {});
                        },
                      ),
                      const SizedBox(height: 12),
                      logsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (e, _) => Text('Gagal memuat audit log: $e'),
                        data: (logs) => _AuditLogTable(logs: logs),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AuditLogTable extends StatelessWidget {
  const _AuditLogTable({required this.logs});

  final List<AuditLog> logs;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppConstants.softBackground,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'Belum ada catatan aktivitas pada Audit Log.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppConstants.textSecondary),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: WidgetStateProperty.all(AppConstants.softBackground),
        columnSpacing: 16,
        dataRowMinHeight: 44,
        dataRowMaxHeight: 72,
        columns: const [
          DataColumn(
            label: Text(
              'Waktu',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
          DataColumn(
            label: Text(
              'Pengguna',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
          DataColumn(
            label: Text(
              'Aksi',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
          DataColumn(
            label: Text(
              'Detail',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        ],
        rows: logs.map((log) {
          return DataRow(
            cells: [
              DataCell(
                Text(
                  AppFormatters.dateTime(log.createdAt),
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.actorName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      log.actorRole.label,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppConstants.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              DataCell(
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppConstants.navyPrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    log.action,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyPrimary,
                    ),
                  ),
                ),
              ),
              DataCell(
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: Text(
                    log.details,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _AppUpdateSettingsCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(updateControllerProvider);
    final info = updateState.updateInfo;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.system_update_rounded,
                  color: AppConstants.navyPrimary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Pembaruan Aplikasi (Tanpa Uninstall)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyHeader,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: updateState.hasUpdate
                        ? AppConstants.statusPaid.withValues(alpha: 0.14)
                        : AppConstants.softBackground,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: updateState.hasUpdate
                          ? AppConstants.statusPaid.withValues(alpha: 0.45)
                          : AppConstants.borderColor,
                    ),
                  ),
                  child: Text(
                    updateState.hasUpdate
                        ? 'Update ${info!.tagName}'
                        : updateState.formattedInstalledVersion,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: updateState.hasUpdate
                          ? AppConstants.statusPaid
                          : AppConstants.navyPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              updateState.message ??
                  'Versi terpasang: ${updateState.formattedInstalledVersion}. Pembaruan dari GitHub Releases dapat diinstal langsung tanpa menghapus aplikasi atau data SQLite.',
              style: const TextStyle(
                fontSize: 12,
                color: AppConstants.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: updateState.isChecking
                        ? null
                        : () async {
                            if (updateState.hasUpdate) {
                              await showDialog<void>(
                                context: context,
                                builder: (_) => const UpdateDialog(),
                              );
                              return;
                            }
                            final latest = await ref
                                .read(updateControllerProvider.notifier)
                                .checkForUpdate(silent: false);
                            if (!context.mounted) return;
                            if (latest != null && latest.hasUpdate) {
                              ref
                                  .read(updateControllerProvider.notifier)
                                  .markAutoDialogShown();
                              await showDialog<void>(
                                context: context,
                                builder: (_) => const UpdateDialog(),
                              );
                            } else {
                              final msg =
                                  ref.read(updateControllerProvider).message ??
                                  'Aplikasi sudah menggunakan versi terbaru.';
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text(msg)));
                            }
                          },
                    icon: updateState.isChecking
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            updateState.hasUpdate
                                ? Icons.download_rounded
                                : Icons.refresh_rounded,
                            size: 18,
                          ),
                    label: Text(
                      updateState.hasUpdate
                          ? 'Update ke ${info!.tagName}'
                          : 'Cek Pembaruan Sekarang',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    ref
                        .read(updateControllerProvider.notifier)
                        .openReleaseInBrowser();
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Releases'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
