import 'package:flutter/material.dart';

import '../models/refill_reminder.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Shown where reordering happens when the smart gauge says the cylinder is
/// nearly done. It is a model-based nudge, never a sensor reading.
class RefillReminderBanner extends StatelessWidget {
  const RefillReminderBanner({
    super.key,
    required this.reminder,
    required this.onReorder,
    required this.onDismiss,
  });

  final RefillReminder reminder;
  final VoidCallback onReorder;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final order = reminder.order;

    return Container(
      key: const ValueKey('refill-reminder'),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppColors.flameSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.flame.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 17,
                color: AppColors.flame,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  t.refillReminderTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('refill-reminder-dismiss'),
                onPressed: onDismiss,
                tooltip: t.refillReminderLater,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 28,
                  height: 28,
                ),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              t.refillReminderBody(reminder.daysLeft),
              style: AppText.label.copyWith(height: 1.35),
            ),
          ),
          if (order != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('refill-reminder-reorder'),
                onPressed: onReorder,
                icon: const Icon(Icons.replay_rounded, size: 16),
                label: Text(t.refillReminderReorder),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.flame,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
