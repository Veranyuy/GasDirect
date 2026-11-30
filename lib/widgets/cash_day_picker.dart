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
