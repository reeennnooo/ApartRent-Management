import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import 'update_controller.dart';

class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key});

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final info = state.updateInfo;

    if (info == null) {
      return AlertDialog(
        title: const Text('Pembaruan Aplikasi'),
        content: Text(state.message ?? 'Memeriksa pembaruan...'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
        ],
      );
    }

    final isDownloading = state.isDownloading;
    final hasCachedApk = state.downloadedApkPath != null;

    return PopScope(
      canPop: !isDownloading,
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppConstants.navyHeader,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Update Aplikasi Tersedia',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyHeader,
                    ),
                  ),
                  Text(
                    'v${info.currentVersion}  →  ${info.tagName} (${info.formattedApkSize})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppConstants.statusPaid,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Safety guarantee pill
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppConstants.statusPaid.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppConstants.statusPaid.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 18,
                        color: AppConstants.statusPaid,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Update langsung tanpa uninstall. Seluruh data unit, tagihan, dan riwayat SQLite Anda tetap aman.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppConstants.textPrimary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (info.releaseNotes.isNotEmpty) ...[
                  const Text(
                    'Catatan Rilis:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.navyPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 160),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppConstants.softBackground,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppConstants.borderColor),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        info.releaseNotes,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppConstants.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (isDownloading) ...[
                  LinearProgressIndicator(
                    value: state.downloadProgress > 0
                        ? state.downloadProgress
                        : null,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(999),
                    color: AppConstants.navyPrimary,
                    backgroundColor: AppConstants.borderColor,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${(state.downloadProgress * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.navyPrimary,
                        ),
                      ),
                      Text(
                        '${_formatBytes(state.downloadedBytes)} / ${_formatBytes(state.totalBytes)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],

                if (state.message != null &&
                    (state.status == AppUpdateStatus.permissionNeeded ||
                        state.status == AppUpdateStatus.readyToInstall ||
                        state.status == AppUpdateStatus.error))
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: state.status == AppUpdateStatus.error
                          ? AppConstants.statusOverdue.withValues(alpha: 0.1)
                          : AppConstants.statusPending.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: state.status == AppUpdateStatus.error
                            ? AppConstants.statusOverdue.withValues(alpha: 0.35)
                            : AppConstants.statusPending.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      state.message!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: state.status == AppUpdateStatus.error
                            ? AppConstants.statusOverdue
                            : AppConstants.navyHeader,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          if (isDownloading)
            TextButton(
              onPressed: controller.cancelDownload,
              child: const Text('Batalkan Unduhan'),
            )
          else ...[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Nanti Saja'),
            ),
            OutlinedButton.icon(
              onPressed: controller.openReleaseInBrowser,
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Browser'),
            ),
            FilledButton.icon(
              onPressed: hasCachedApk
                  ? controller.installDownloadedApk
                  : controller.downloadAndInstall,
              icon: Icon(
                hasCachedApk
                    ? Icons.install_mobile_rounded
                    : Icons.download_rounded,
                size: 17,
              ),
              label: Text(hasCachedApk ? 'Pasang Sekarang' : 'Unduh & Pasang'),
            ),
          ],
        ],
      ),
    );
  }
}
