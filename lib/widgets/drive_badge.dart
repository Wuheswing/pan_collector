import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import 'glass_widgets.dart';

class DriveBadge extends StatelessWidget {
  const DriveBadge({super.key, required this.type, this.compact = false});

  final CloudDriveType type;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 8,
        vertical: compact ? 3 : 3.5,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? type.color.withValues(alpha: 0.16)
            : type.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: type.color.withValues(alpha: isDark ? 0.36 : 0.28),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DriveMiniIcon(type: type, size: compact ? 13 : 14),
          const SizedBox(width: 5),
          Text(
            compact ? type.shortLabel : type.label,
            style: TextStyle(
              color: isDark ? Colors.white.withValues(alpha: 0.92) : type.color,
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class LinkStatusBadge extends StatelessWidget {
  const LinkStatusBadge({super.key, required this.status});

  final LinkStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      LinkStatus.valid => (const Color(0xFF22C55E), Icons.check_circle_rounded),
      LinkStatus.invalid => (const Color(0xFFEF4444), Icons.cancel_rounded),
      LinkStatus.unchecked => (Colors.grey, Icons.help_outline_rounded),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            status.label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
