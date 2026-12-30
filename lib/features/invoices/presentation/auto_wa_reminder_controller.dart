import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/services/auto_wa_reminder_service.dart';
import '../../../core/services/notification_service.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../settings/domain/app_settings.dart';

/// All H-2 targets for today (both pending and already reminded today).
final autoWaTargetsProvider = FutureProvider<List<WaReminderTarget>>((
  ref,
) async {
  ref.watch(dataRefreshTriggerProvider);
  final settings = await ref.watch(settingsRepositoryProvider).getSettings();
  if (!settings.autoWaEnabled) return const [];
  return ref
      .watch(autoWaReminderServiceProvider)
      .findDueTargets(settings: settings, includeAlreadyReminded: true);
});

final autoWaPendingCountProvider = Provider<int>((ref) {
  final asyncTargets = ref.watch(autoWaTargetsProvider);
  return asyncTargets.maybeWhen(
    data: (targets) => targets.where((t) => !t.alreadyReminded).length,
    orElse: () => 0,
  );
});

final autoWaBannerDismissedProvider = StateProvider<bool>((ref) => false);

/// Set to `false` in offline widget tests that should not trigger startup dispatch.
final autoRunWaCheckOnStartupProvider = Provider<bool>((ref) => true);

class AutoWaReminderController {
  AutoWaReminderController(this._ref);

  final Ref _ref;
  bool _hasRunStartup = false;

  Future<AutoWaRunSummary?> syncAndRunStartupCheck() async {
    if (_hasRunStartup) return null;
    _hasRunStartup = true;

    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final service = _ref.read(autoWaReminderServiceProvider);
    await service.syncNativeBackgroundScheduler(settings);

    if (!settings.autoWaEnabled) return null;
    final actor = _ref.read(currentUserProvider);
    final summary = await service.runAutomaticCheckAndDispatch(
      settings: settings,
      actor: actor,
      notifyAndroidSystem: true,
    );
    if (summary.autoSentCount > 0) {
      notifyDataChanged(_ref);
    }
    return summary;
  }

  Future<AutoWaRunSummary> runManualCheckAndDispatch() async {
    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final service = _ref.read(autoWaReminderServiceProvider);
    await service.syncNativeBackgroundScheduler(settings);

    final actor = _ref.read(currentUserProvider);
    final summary = await service.runAutomaticCheckAndDispatch(
      settings: settings,
      actor: actor,
      notifyAndroidSystem: true,
    );
    notifyDataChanged(_ref);
    return summary;
  }

  Future<NotificationResult> sendSingleTarget(
    WaReminderTarget target, {
    String? customMessage,
    bool forceWhatsAppApp = false,
  }) async {
    final settings = await _ref.read(settingsRepositoryProvider).getSettings();
    final actor = _ref.read(currentUserProvider);
    final result = await _ref
        .read(autoWaReminderServiceProvider)
        .sendSingleTarget(
          target: target,
          settings: settings,
          actor: actor,
          customMessage: customMessage,
          forceWhatsAppApp: forceWhatsAppApp,
        );
    notifyDataChanged(_ref);
    return result;
  }

  Future<void> syncSchedule(AppSettings settings) async {
    await _ref
        .read(autoWaReminderServiceProvider)
        .syncNativeBackgroundScheduler(settings);
  }
}

final autoWaReminderControllerProvider = Provider<AutoWaReminderController>(
  (ref) => AutoWaReminderController(ref),
);
