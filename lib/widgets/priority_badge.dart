import 'package:flutter/material.dart';
import '../models/train_announcement.dart';
import '../theme/app_theme.dart';

class PriorityBadge extends StatelessWidget {
  final AnnouncementPriority priority;
  const PriorityBadge({super.key, required this.priority});

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (priority) {
      case AnnouncementPriority.high:
        bg = AppColors.priorityHighContainer;
        fg = AppColors.priorityHigh;
      case AnnouncementPriority.medium:
        bg = AppColors.priorityMediumContainer;
        fg = AppColors.priorityMedium;
      case AnnouncementPriority.low:
        bg = AppColors.priorityLowContainer;
        fg = AppColors.priorityLow;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        priority.displayName,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}
