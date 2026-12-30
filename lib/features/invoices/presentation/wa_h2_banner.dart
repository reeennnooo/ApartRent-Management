import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import 'auto_wa_reminder_controller.dart';
import 'wa_h2_queue_sheet.dart';

class WaH2NotificationBanner extends ConsumerWidget {
  const WaH2NotificationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingCount = ref.watch(autoWaPendingCountProvider);
    final dismissed = ref.watch(autoWaBannerDismissedProvider);

    if (pendingCount <= 0 || dismissed) {
      return const SizedBox.shrink();
    }

    final settings =
        ref.watch(appSettingsProvider).valueOrNull ?? AppSettings.defaults();
    final daysBefore = settings.autoWaDaysBefore;

    return Material(
      color: const Color(0xFF065F46),
      child: InkWell(
        onTap: () {
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => const WaH2ReminderQueueSheet(),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.chat_rounded,
                  size: 17,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tagih WA H-$daysBefore: $pendingCount penyewa jatuh tempo $daysBefore hari lagi',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${settings.effectiveCompanyName} • Ketuk untuk kirim WA otomatis',
                      style: const TextStyle(
                        color: Color(0xFFD1FAE5),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF065F46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const WaH2ReminderQueueSheet(),
                  );
                },
                child: const Text(
                  'Kirim WA',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Tutup sementara',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: Color(0xFFD1FAE5),
                ),
                onPressed: () {
                  ref.read(autoWaBannerDismissedProvider.notifier).state = true;
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
