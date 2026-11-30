import 'order.dart';
import 'payment_method.dart';
import 'rider.dart';

/// Normalises [moment] to its calendar day, the unit a cash handover is
/// reconciled on.
DateTime cashDayOf(DateTime moment) =>
    DateTime(moment.year, moment.month, moment.day);

/// True when [a] and [b] fall on the same calendar day.
bool isSameCashDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `YYYY-MM-DD`, the value stored in `cash_handovers.business_date`.
String cashDateKey(DateTime day) {
  final target = cashDayOf(day);
  final month = target.month.toString().padLeft(2, '0');
  final date = target.day.toString().padLeft(2, '0');
  return '${target.year}-$month-$date';
}

DateTime _parseDay(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return cashDayOf(parsed);
  }
  return cashDayOf(DateTime.now());
}

/// What a rider reports handing to the depot for one business day.
///
/// [varianceFcfa] is stamped when the handover is confirmed (by the database
/// trigger in production), so correcting an order later never rewrites the
/// difference the depot and the rider agreed on.
class CashHandover {
  const CashHandover({
    required this.riderId,
    required this.day,
    required this.amountFcfa,
    this.varianceFcfa = 0,
    this.orderCount = 0,
    this.note = '',
    this.confirmedAt,
  });

  final String riderId;
  final DateTime day;

  /// Cash the rider says they handed over.
  final int amountFcfa;

  /// Handed over minus cash due on the day: negative is short, positive is
  /// over, zero is balanced. Recorded once, at confirmation.
  final int varianceFcfa;

  /// Cash deliveries the due was computed from.
  final int orderCount;
  final String note;
  final DateTime? confirmedAt;

  factory CashHandover.fromJson(Map<String, dynamic> json) => CashHandover(
    riderId: json['rider_id'] as String? ?? '',
    day: _parseDay(json['business_date']),
    amountFcfa: (json['amount_fcfa'] as num?)?.toInt() ?? 0,
    varianceFcfa: (json['variance_fcfa'] as num?)?.toInt() ?? 0,
    orderCount: (json['order_count'] as num?)?.toInt() ?? 0,
    note: json['note'] as String? ?? '',
    confirmedAt: DateTime.tryParse(json['confirmed_at'] as String? ?? ''),
  );
}

/// How a rider's handover ended up against the cash they collected.
enum CashVarianceState { unconfirmed, short, balanced, over }

/// The cash position a rider, depot and admin view all read the same way.
///
/// A confirmed day keeps the variance stamped with its handover: recomputing it
/// from today's orders would rewrite what the rider and the depot agreed on.
mixin CashPosition {
  CashHandover? get handover;

  int get cashDueFcfa;

  bool get isConfirmed => handover != null;

  int get handedOverFcfa => handover?.amountFcfa ?? 0;

  /// Handed over minus due: negative is short, positive is over.
  int get varianceFcfa => handover?.varianceFcfa ?? -cashDueFcfa;

  CashVarianceState get varianceState {
    if (!isConfirmed) return CashVarianceState.unconfirmed;
    final variance = varianceFcfa;
    if (variance < 0) return CashVarianceState.short;
    if (variance > 0) return CashVarianceState.over;
    return CashVarianceState.balanced;
  }
}

/// One rider's cash position for one business day.
class RiderCashLine with CashPosition {
  const RiderCashLine({
    required this.riderId,
    required this.riderName,
    this.distributorId = '',
    this.distributorName = '',
    this.cashDueFcfa = 0,
    this.cashOrders = 0,
    this.handover,
  });

  final String riderId;
  final String riderName;
  final String distributorId;
  final String distributorName;

  /// Total of the cash orders the rider delivered on the day.
  @override
  final int cashDueFcfa;

  /// How many delivered orders that total covers.
  final int cashOrders;

  @override
  final CashHandover? handover;
}

/// The rider's own end-of-day cash position, as their workspace sees it.
class RiderCashDay with CashPosition {
  const RiderCashDay({
    required this.day,
    this.cashDueFcfa = 0,
    this.cashOrders = 0,
    this.handover,
  });

  final DateTime day;

  @override
  final int cashDueFcfa;

  final int cashOrders;

  @override
  final CashHandover? handover;

  /// True once the day's cash is confirmed and matches exactly.
  bool get isSettled => varianceState == CashVarianceState.balanced;

  /// Nothing to hand over and nothing confirmed.
  bool get isEmpty => cashDueFcfa == 0 && !isConfirmed;

  /// `rider_cash_day()` returns one row: the day's due, any handover and the
  /// variance the server recorded at confirmation.
  factory RiderCashDay.fromRpc(Map<String, dynamic> row, {DateTime? day}) =>
      RiderCashDay(
        day: cashDayOf(day ?? DateTime.now()),
        cashDueFcfa: (row['cash_due_fcfa'] as num?)?.toInt() ?? 0,
        cashOrders: (row['cash_orders'] as num?)?.toInt() ?? 0,
        handover: row['handed_over_fcfa'] == null
            ? null
            : CashHandover(
                riderId: row['rider_id'] as String? ?? '',
                day: cashDayOf(day ?? DateTime.now()),
                amountFcfa: (row['handed_over_fcfa'] as num?)?.toInt() ?? 0,
                varianceFcfa: (row['variance_fcfa'] as num?)?.toInt() ?? 0,
                orderCount: (row['cash_orders'] as num?)?.toInt() ?? 0,
                confirmedAt: DateTime.tryParse(
                  row['confirmed_at'] as String? ?? '',
                ),
              ),
      );
}

/// Every rider's cash for one business day, for a depot or the platform.
class CashReconciliation {
  CashReconciliation({
    required this.day,
    required List<RiderCashLine> lines,
    this.unassignedDueFcfa = 0,
    this.unassignedOrders = 0,
  }) : lines = List.unmodifiable(lines);

  final DateTime day;
  final List<RiderCashLine> lines;

  /// Delivered cash orders with no rider. Nobody can hand them over, but the
  /// cash still left the depot, so they are reported apart from rider lines
  /// rather than silently dropped.
  final int unassignedDueFcfa;
  final int unassignedOrders;

  bool get hasUnassigned => unassignedOrders > 0;

  /// Riders who have not confirmed a handover today, largest amount first.
  List<RiderCashLine> get unconfirmed => [
    for (final line in lines)
      if (!line.isConfirmed) line,
  ];

  /// Confirmed handovers that came up short.
  List<RiderCashLine> get shorts => [
    for (final line in lines)
      if (line.varianceState == CashVarianceState.short) line,
  ];

  int get totalDueFcfa =>
      lines.fold(0, (sum, line) => sum + line.cashDueFcfa) + unassignedDueFcfa;

  int get totalHandedOverFcfa =>
      lines.fold(0, (sum, line) => sum + line.handedOverFcfa);

  /// Sum of the variances the confirmed handovers stamped. Riders still to
  /// hand over are pending, not short, so their due is not counted here.
  int get totalVarianceFcfa => lines
      .where((line) => line.isConfirmed)
      .fold(0, (sum, line) => sum + line.varianceFcfa);

  int get confirmedCount => lines.where((line) => line.isConfirmed).length;

  bool get isEmpty => lines.isEmpty && !hasUnassigned;

  /// Lines grouped under their depot name, so the admin view reads by depot
  /// without a second lookup.
  Map<String, List<RiderCashLine>> get byDepot {
    final groups = <String, List<RiderCashLine>>{};
    for (final line in lines) {
      final key = line.distributorName.isNotEmpty
          ? line.distributorName
          : line.distributorId;
      groups.putIfAbsent(key, () => <RiderCashLine>[]).add(line);
    }
    return groups;
  }

  /// Builds the day's report from orders, riders and confirmed handovers.
  ///
  /// Only delivered cash-on-delivery orders count; mobile-money orders are
  /// already settled by the gateway. Delivered cash with no assigned rider
  /// cannot be traced to anyone's handover, so it is totalled separately.
  factory CashReconciliation.forDay({
    required DateTime day,
    required Iterable<Rider> riders,
    required Iterable<Order> orders,
    Iterable<CashHandover> handovers = const <CashHandover>[],
    String? distributorId,
    Map<String, String> depotNames = const <String, String>{},
  }) {
    final target = cashDayOf(day);
    final due = <String, int>{};
    final counts = <String, int>{};
    final names = <String, String>{};
    var unassignedDue = 0;
    var unassignedOrders = 0;

    for (final order in orders) {
      if (order.status != OrderStatus.delivered) continue;
      if (order.paymentMethod != PaymentMethod.cashOnDelivery) continue;
      if (!isSameCashDay(order.createdAt, target)) continue;
      if (distributorId != null && order.distributorId != distributorId) {
        continue;
      }
      final riderId = order.riderId ?? order.rider?.id;
      if (riderId == null || riderId.isEmpty) {
        unassignedDue += order.totalFcfa;
        unassignedOrders++;
        continue;
      }
      due[riderId] = (due[riderId] ?? 0) + order.totalFcfa;
      counts[riderId] = (counts[riderId] ?? 0) + 1;
      final name = order.rider?.name;
      if (name != null && name.isNotEmpty) names[riderId] = name;
    }

    final handoverFor = <String, CashHandover>{};
    for (final handover in handovers) {
      if (!isSameCashDay(handover.day, target)) continue;
      handoverFor[handover.riderId] = handover;
    }

    final rows = <RiderCashLine>[];
    final seen = <String>{};
    for (final rider in riders) {
      final depotId = rider.distributorId.isEmpty
          ? (distributorId ?? '')
          : rider.distributorId;
      if (distributorId != null && depotId != distributorId) continue;
      final hasDue = due.containsKey(rider.id);
      final handover = handoverFor[rider.id];
      if (!hasDue && handover == null) continue;
      seen.add(rider.id);
      rows.add(
        RiderCashLine(
          riderId: rider.id,
          riderName: rider.name,
          distributorId: depotId,
          distributorName: depotNames[depotId] ?? '',
          cashDueFcfa: due[rider.id] ?? 0,
          cashOrders: counts[rider.id] ?? 0,
          handover: handover,
        ),
      );
    }

    // Cash owed by a rider who has left the roster still has to surface, so
    // their day is included even without a rider row.
    for (final entry in due.entries) {
      if (seen.contains(entry.key)) continue;
      rows.add(
        RiderCashLine(
          riderId: entry.key,
          riderName: names[entry.key] ?? '',
          distributorId: distributorId ?? '',
          distributorName: depotNames[distributorId] ?? '',
          cashDueFcfa: entry.value,
          cashOrders: counts[entry.key] ?? 0,
          handover: handoverFor[entry.key],
        ),
      );
    }

    rows.sort((a, b) {
      if (a.isConfirmed != b.isConfirmed) return a.isConfirmed ? 1 : -1;
      final variance = a.varianceFcfa.compareTo(b.varianceFcfa);
      if (variance != 0) return variance;
      return a.riderName.compareTo(b.riderName);
    });

    return CashReconciliation(
      day: target,
      lines: rows,
      unassignedDueFcfa: unassignedDue,
      unassignedOrders: unassignedOrders,
    );
  }
}
