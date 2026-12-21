import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../domain/dashboard_summary.dart';

final dashboardPeriodProvider = StateProvider<String>(
  (ref) => AppFormatters.currentPeriod(),
);

final dashboardSummaryProvider = FutureProvider<DashboardSummary>((ref) async {
  ref.watch(dataRefreshTriggerProvider);
  final period = ref.watch(dashboardPeriodProvider);
  return ref.watch(invoiceRepositoryProvider).getDashboardSummary(period);
});
