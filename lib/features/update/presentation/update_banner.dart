import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import 'update_controller.dart';
import 'update_dialog.dart';

class UpdateNotificationBanner extends ConsumerWidget {
  const UpdateNotificationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final info = state.updateInfo;

    if (!state.hasUpdate || state.hasDismissedBanner || info == null) {
      return const SizedBox.shrink();
    }

    return Material(
      color: AppConstants.navyPrimary,
      child: InkWell(
        onTap: () {
          showDialog<void>(
            context: context,
            barrierDismissible: !state.isDownloading,
            builder: (_) => const UpdateDialog(),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppConstants.statusPaid.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.system_update_rounded,
                  size: 18,
                  color: AppConstants.statusPaid,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pembaruan ${info.tagName} tersedia!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Text(
                      'Ketuk untuk update langsung tanpa uninstall.',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppConstants.statusPaid,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    barrierDismissible: !state.isDownloading,
                    builder: (_) => const UpdateDialog(),
                  );
                },
                child: const Text(
                  'Update',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Tutup sementara',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Color(0xFFCBD5E1),
                ),
                onPressed: () {
                  ref.read(updateControllerProvider.notifier).dismissBanner();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
