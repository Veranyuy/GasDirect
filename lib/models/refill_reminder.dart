import 'dart:math' as math;

import 'order.dart';
import 'usage_survey.dart';

/// A gauge-driven nudge to refill, offered while the estimate says the
/// cylinder is nearly done and no refill is already on its way.
class RefillReminder {
  const RefillReminder({
    required this.daysLeft,
    required this.sizeKg,
    this.order,
  });

  /// How far ahead the estimate counts as "running low".
  static const int windowDays = 3;

  /// Whole days left, rounded up, so 1 means today or tomorrow.
  final int daysLeft;

  /// Cylinder size the estimate is based on.
  final double sizeKg;

  /// The latest past cylinder order, ready for one-tap reorder.
  final Order? order;

  /// Null when there is no estimate, the gauge is still healthy, or a cylinder
  /// refill has already been ordered.
  static RefillReminder? from(GasDepletion? depletion, List<Order> orders) {
    if (depletion == null || depletion.daysLeft > windowDays) return null;
    Order? last;
    for (final order in orders) {
      if (!order.hasGas) continue;
      // An active refill needs no nudge; the newest past one is the repeat.
      if (order.status.isActive) return null;
      if (order.status == OrderStatus.cancelled) continue;
      last ??= order;
    }
    return RefillReminder(
      daysLeft: math.max(0, depletion.daysLeft.ceil()),
      sizeKg: depletion.survey.sizeKg,
      order: last,
    );
  }
}
