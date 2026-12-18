import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';

class DriveBadge extends StatelessWidget {
  const DriveBadge({super.key, required this.type, this.compact = false});

  final CloudDriveType type;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2.5 : 3.5,
      ),
      decoration: BoxDecoration(
        color: type.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: type.color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Text(
        compact ? type.shortLabel : type.label,
        style: TextStyle(
          color: type.color,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
          height: 1.1,
        ),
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
      LinkStatus.valid => (const Color(0xFF16A34A), Icons.check_circle_rounded),
      LinkStatus.invalid => (const Color(0xFFDC2626), Icons.cancel_rounded),
      LinkStatus.unchecked => (Colors.grey, Icons.help_outline_rounded),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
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
