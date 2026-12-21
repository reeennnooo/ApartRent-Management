import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/rbac_guard.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/role_switcher_sheet.dart';
import '../../dashboard/presentation/dashboard_screen.dart';
import '../../history/presentation/history_screen.dart';
import '../../invoices/presentation/invoices_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../units/presentation/units_screen.dart';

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

  void _openRoleSwitcher() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const RoleSwitcherSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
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
                        Icons.swap_horiz_rounded,
                        size: 15,
                        color: Color(0xFFCBD5E1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: IndexedStack(
        index: effectiveIndex,
        children: tabs.map((t) => t.page).toList(),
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
