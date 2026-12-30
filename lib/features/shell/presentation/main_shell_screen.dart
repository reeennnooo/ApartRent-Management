import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/rbac_guard.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/role_switcher_sheet.dart';
import '../../dashboard/presentation/dashboard_screen.dart';
import '../../history/presentation/history_screen.dart';
import '../../invoices/presentation/auto_wa_reminder_controller.dart';
import '../../invoices/presentation/invoices_screen.dart';
import '../../invoices/presentation/wa_h2_banner.dart';
import '../../invoices/presentation/wa_h2_queue_sheet.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../units/presentation/units_screen.dart';
import '../../update/presentation/update_banner.dart';
import '../../update/presentation/update_controller.dart';
import '../../update/presentation/update_dialog.dart';

class _ShellTabSpec {
  const _ShellTabSpec({
    required this.title,
    required this.navLabel,
    required this.icon,
    required this.selectedIcon,
    required this.page,
  });

  final String title;
  final String navLabel;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}

class MainShellScreen extends ConsumerStatefulWidget {
  const MainShellScreen({super.key});

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (ref.read(autoCheckUpdatesProvider)) {
        ref
            .read(updateControllerProvider.notifier)
            .checkForUpdate(silent: true);
      }
      if (ref.read(autoRunWaCheckOnStartupProvider)) {
        ref.read(autoWaReminderControllerProvider).syncAndRunStartupCheck();
      }
      final shouldOpenWaQueue = await ref
          .read(autoWaReminderServiceProvider)
          .consumeOpenWaQueueIntent();
      if (shouldOpenWaQueue && mounted) {
        await _openWaH2Queue();
      }
    });
  }

  Future<void> _openWaH2Queue() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const WaH2ReminderQueueSheet(),
    );
  }

  void _openRoleSwitcher() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const RoleSwitcherSheet(),
    );
  }

  Future<void> _openUpdateDialog() async {
    final updateState = ref.read(updateControllerProvider);
    await showDialog<void>(
      context: context,
      barrierDismissible: !updateState.isDownloading,
      builder: (_) => const UpdateDialog(),
    );
  }

  Future<void> _handleAppBarUpdateTap() async {
    final current = ref.read(updateControllerProvider);
    if (current.hasUpdate) {
      await _openUpdateDialog();
      return;
    }

    final info = await ref
        .read(updateControllerProvider.notifier)
        .checkForUpdate(silent: false);
    if (!mounted) return;
    if (info != null && info.hasUpdate) {
      ref.read(updateControllerProvider.notifier).markAutoDialogShown();
      await _openUpdateDialog();
    } else {
      final msg =
          ref.read(updateControllerProvider).message ??
          'Aplikasi sudah menggunakan versi terbaru.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Automatically show update notification dialog once when a new release is detected
    ref.listen<AppUpdateState>(updateControllerProvider, (previous, next) {
      if (next.hasUpdate && !next.hasShownAutoDialog) {
        ref.read(updateControllerProvider.notifier).markAutoDialogShown();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openUpdateDialog();
        });
      }
    });

    final user = ref.watch(currentUserProvider);
    final updateState = ref.watch(updateControllerProvider);
    final canOpenSettings = RbacGuard.canUser(
      user,
      AppPermission.accessSettings,
    );

    final tabs = <_ShellTabSpec>[
      const _ShellTabSpec(
        title: 'Dasbor ApartRent',
        navLabel: 'Dasbor',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard_rounded,
        page: DashboardScreen(),
      ),
      const _ShellTabSpec(
        title: 'Tagihan Sewa Bulanan',
        navLabel: 'Tagihan',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        page: InvoicesScreen(),
      ),
      const _ShellTabSpec(
        title: 'Riwayat & Rekonsiliasi',
        navLabel: 'Riwayat',
        icon: Icons.history_outlined,
        selectedIcon: Icons.history_rounded,
        page: HistoryScreen(),
      ),
      const _ShellTabSpec(
        title: 'Master Unit & Kontrak',
        navLabel: 'Unit',
        icon: Icons.apartment_outlined,
        selectedIcon: Icons.apartment_rounded,
        page: UnitsScreen(),
      ),
      if (canOpenSettings)
        const _ShellTabSpec(
          title: 'Pengaturan & Audit Log',
          navLabel: 'Pengaturan',
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings_rounded,
          page: SettingsScreen(),
        ),
    ];

    final effectiveIndex = _selectedIndex >= tabs.length ? 0 : _selectedIndex;
    final activeTab = tabs[effectiveIndex];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(activeTab.title),
            const Text(
              AppConstants.appName,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFFCBD5E1),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: updateState.hasUpdate
                ? 'Update ${updateState.updateInfo!.tagName} tersedia'
                : 'Cek Pembaruan Aplikasi',
            onPressed: updateState.isChecking ? null : _handleAppBarUpdateTap,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                if (updateState.isChecking)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(Icons.system_update_rounded, size: 22),
                if (updateState.hasUpdate)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppConstants.statusPaid,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppConstants.navyHeader,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _openRoleSwitcher,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppConstants.navyPrimary,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        user.isAdmin
                            ? Icons.admin_panel_settings_rounded
                            : Icons.badge_outlined,
                        size: 16,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Text(
                          user.role.label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: Color(0xFFCBD5E1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          const UpdateNotificationBanner(),
          const WaH2NotificationBanner(),
          Expanded(
            child: IndexedStack(
              index: effectiveIndex,
              children: tabs.map((t) => t.page).toList(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: effectiveIndex,
        onDestinationSelected: (idx) {
          setState(() => _selectedIndex = idx);
        },
        destinations: tabs
            .map(
              (tab) => NavigationDestination(
                icon: Icon(tab.icon),
                selectedIcon: Icon(tab.selectedIcon),
                label: tab.navLabel,
              ),
            )
            .toList(),
      ),
    );
  }
}
