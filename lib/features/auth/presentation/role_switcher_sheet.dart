import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../update/presentation/update_controller.dart';
import '../../update/presentation/update_dialog.dart';
import 'auth_controller.dart';

class RoleSwitcherSheet extends ConsumerWidget {
  const RoleSwitcherSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final current = authState.currentUser;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppConstants.borderColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Profil Akun Admin',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: AppConstants.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Anda masuk dengan akses penuh Admin tunggal. Nama, email, dan PIN dapat diubah melalui tab Pengaturan.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppConstants.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            if (current != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppConstants.navyPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppConstants.navyPrimary,
                    width: 1.4,
                  ),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 20,
                      backgroundColor: AppConstants.navyHeader,
                      child: Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            current.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.textPrimary,
                            ),
                          ),
                          Text(
                            '${current.role.label} • ${current.email}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppConstants.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.verified_rounded,
                      color: AppConstants.statusPaid,
                      size: 20,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Consumer(
              builder: (context, ref, _) {
                final updateState = ref.watch(updateControllerProvider);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppConstants.softBackground,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppConstants.borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.system_update_rounded,
                        size: 18,
                        color: AppConstants.navyPrimary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Versi ${updateState.formattedInstalledVersion}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppConstants.textPrimary,
                              ),
                            ),
                            Text(
                              updateState.hasUpdate
                                  ? 'Pembaruan ${updateState.updateInfo!.tagName} tersedia'
                                  : 'Update otomatis tanpa uninstall',
                              style: TextStyle(
                                fontSize: 11,
                                color: updateState.hasUpdate
                                    ? AppConstants.statusPaid
                                    : AppConstants.textSecondary,
                                fontWeight: updateState.hasUpdate
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: updateState.isChecking
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final navigator = Navigator.of(context);
                                if (updateState.hasUpdate) {
                                  navigator.pop();
                                  await showDialog<void>(
                                    context: navigator.context,
                                    builder: (_) => const UpdateDialog(),
                                  );
                                  return;
                                }
                                final info = await ref
                                    .read(updateControllerProvider.notifier)
                                    .checkForUpdate(silent: false);
                                if (!navigator.mounted) return;
                                if (info != null && info.hasUpdate) {
                                  navigator.pop();
                                  await showDialog<void>(
                                    context: navigator.context,
                                    builder: (_) => const UpdateDialog(),
                                  );
                                } else {
                                  final msg =
                                      ref
                                          .read(updateControllerProvider)
                                          .message ??
                                      'Aplikasi sudah menggunakan versi terbaru.';
                                  messenger.showSnackBar(
                                    SnackBar(content: Text(msg)),
                                  );
                                }
                              },
                        child: Text(
                          updateState.hasUpdate ? 'Update' : 'Cek Update',
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppConstants.statusOverdue,
                side: const BorderSide(color: AppConstants.statusOverdue),
              ),
              onPressed: () async {
                Navigator.of(context).pop();
                await ref.read(authControllerProvider.notifier).logout();
              },
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Keluar ke Layar Login'),
            ),
          ],
        ),
      ),
    );
  }
}
