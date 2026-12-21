import 'package:material_ui/material_ui.dart';

import '../../features/invoices/domain/invoice.dart';
import '../../features/units/domain/apartment_unit.dart';
import '../constants/app_constants.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  factory StatusBadge.fromInvoiceStatus(InvoiceStatus status) {
    return switch (status) {
      InvoiceStatus.paid => const StatusBadge(
        label: 'Lunas',
        color: AppConstants.statusPaid,
        icon: Icons.check_circle_rounded,
      ),
      InvoiceStatus.pending => const StatusBadge(
        label: 'Menunggu',
        color: AppConstants.statusPending,
        icon: Icons.schedule_rounded,
      ),
      InvoiceStatus.overdue => const StatusBadge(
        label: 'Terlambat',
        color: AppConstants.statusOverdue,
        icon: Icons.warning_amber_rounded,
      ),
    };
  }

  factory StatusBadge.fromUnitStatus(UnitStatus status) {
    return switch (status) {
      UnitStatus.occupied => const StatusBadge(
        label: 'Terisi',
        color: AppConstants.statusPaid,
        icon: Icons.person_rounded,
      ),
      UnitStatus.vacant => const StatusBadge(
        label: 'Kosong',
        color: AppConstants.textSecondary,
        icon: Icons.meeting_room_outlined,
      ),
    };
  }

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
