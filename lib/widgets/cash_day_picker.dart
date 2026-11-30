import 'package:flutter/material.dart';

import '../models/cash_reconciliation.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// The business day a cash report is showing, with a calendar behind it.
///
/// A receipt filed yesterday can still be wrong today, so the day is part of
/// the report rather than always "today".
class CashDayButton extends StatelessWidget {
  const CashDayButton({super.key, required this.day, required this.onPressed});

  final DateTime day;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.event_outlined, size: 16),
      label: Text(cashDayLabel(day)),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.inkMuted,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 28),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Asks for a business day to review. Today in Douala is the last day offered:
/// a handover cannot exist for a day that has not happened yet.
Future<DateTime?> showCashDayPicker({
  required BuildContext context,
  required DateTime initialDay,
}) {
  final last = businessDayOf(DateTime.now());
  final first = DateTime(last.year - 1, last.month, last.day);
  final initial = initialDay.isAfter(last)
      ? last
      : (initialDay.isBefore(first) ? first : initialDay);
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: last,
  );
}

/// The earlier days whose cash is still to be confirmed, offered beside the
/// day button so a forgotten receipt is one tap away instead of a hunt through
/// the calendar.
class OpenCashDaysButton extends StatelessWidget {
  const OpenCashDaysButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.history_rounded, size: 16),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.flame,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 28),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Lists the days [OpenCashDaysButton] is about, and returns the one the reader
/// picked so the report can be pointed at it.
Future<DateTime?> showOpenCashDaysDialog({
  required BuildContext context,
  required List<OpenCashDay> days,
  required String title,
  required String help,
  required String Function(OpenCashDay day) line,
  required String closeLabel,
}) {
  final height = (days.length * 56.0).clamp(56.0, 300.0);
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.cardTitle),
            const SizedBox(height: 4),
            Text(
              help,
              style: AppText.label.copyWith(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: height,
              child: ListView(
                children: [
                  for (final day in days)
                    ListTile(
                      key: ValueKey(
                        'open-cash-day-${cashDateKey(day.day)}',
                      ),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        cashDayLabel(day.day),
                        style: AppText.label.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        line(day),
                        style: AppText.label.copyWith(fontSize: 10.5),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.inkMuted,
                      ),
                      onTap: () => Navigator.of(sheet).pop(day.day),
                    ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(sheet).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkMuted,
                ),
                child: Text(closeLabel),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
