import 'order.dart';
import 'payment_method.dart';
import 'rider.dart';

/// Normalises [moment] to the calendar day it already names, the unit a cash
/// handover is reconciled on.
///
/// This is a truncation, not a timezone conversion: it keeps whichever day
/// [moment] is written in. Use [businessDayOf] for an instant that can arrive
/// in any zone, which every order timestamp can.
DateTime cashDayOf(DateTime moment) =>
    DateTime(moment.year, moment.month, moment.day);

/// Douala runs on UTC+1 all year: Cameroon has never observed daylight saving,
/// so the depot's business day is a fixed offset from UTC.
const Duration doualaUtcOffset = Duration(hours: 1);

/// The depot's business day containing [moment], whatever zone it carries.
///
/// A row read from Postgres arrives as a UTC instant (`...Z`), while one built
/// from `DateTime.now()` is in the phone's zone. Reading `.day` off either
/// would put a delivery closed at 00:10 in Douala on the previous day, which is
/// how the depot's report used to lose late-night cash.
DateTime businessDayOf(DateTime moment) {
  final douala = moment.toUtc().add(doualaUtcOffset);
  return DateTime(douala.year, douala.month, douala.day);
}

/// The UTC instants that start and end [day] in Douala.
///
/// A day the server reports as `2026-11-30` starts at 2026-11-29T23:00Z, not at
/// the UTC midnight a phone would have computed from it.
({DateTime start, DateTime end}) businessDayWindow(DateTime day) {
  final start = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).subtract(doualaUtcOffset);
  return (start: start, end: start.add(const Duration(days: 1)));
}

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

/// The business day an order's cash belongs to: the day it was delivered in
/// Douala.
///
/// An order placed at 23:50 and delivered at 00:10 is the next day's cash, even
/// though its `createdAt` says otherwise. Orders from before
/// `orders.delivered_at` existed fall back to the creation day, which is the day
/// they were counted on before.
///
/// Both timestamps are resolved through [businessDayOf], so a row parsed from
/// Postgres (UTC) and a fixture built from `DateTime.now()` land on the same
/// day as the SQL window that selected them.
DateTime orderCashDay(Order order) =>
    businessDayOf(order.deliveredAt ?? order.createdAt);

DateTime _parseDay(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return cashDayOf(parsed);
  }
  return cashDayOf(DateTime.now());
}

/// One correction the depot signed onto a confirmed handover: the difference it
/// made to the amount the rider filed, and why.
///
/// A receipt is never rewritten, so a mistyped amount is fixed by adding this
/// beside it and reading the two together ([CashHandover.settledAmountFcfa]).
class CashHandoverAdjustment {
  const CashHandoverAdjustment({
    required this.deltaFcfa,
    required this.reason,
    this.at,
    this.by,
  });

  /// Added to the filed amount: negative when the receipt was too high.
  final int deltaFcfa;
  final String reason;
  final DateTime? at;

  /// Who signed it: the depot's business name, or the admin's account email.
  /// Null when the trail does not name the signer, and the row then reads the
  /// reason alone.
  final String? by;

  factory CashHandoverAdjustment.fromJson(Map<String, dynamic> json) =>
      CashHandoverAdjustment(
        deltaFcfa: (json['delta_fcfa'] as num?)?.toInt() ?? 0,
        reason: json['reason'] as String? ?? '',
        at: DateTime.tryParse(json['created_at'] as String? ?? ''),
        by: _signerFrom(json['adjusted_by_name']),
      );
}

/// The signer label as a name to print, or null when there is none.
String? _signerFrom(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Reads the corrections a receipt carries, oldest first.
///
/// The nested select and the rider's day RPC both send `delta_fcfa`, `reason`
/// and `created_at`, but PostgREST does not order an embedded select, so the
/// trail is put in the order it was signed here: the row caption quotes the
/// newest correction, which would otherwise be whichever row came back last.
List<CashHandoverAdjustment> _adjustmentsFrom(Object? value) {
  final rows = [
    if (value is List)
      for (final row in value)
        if (row is Map)
          CashHandoverAdjustment.fromJson(Map<String, dynamic>.from(row)),
  ];
  final indexed = [for (var i = 0; i < rows.length; i++) (i, rows[i])];
  indexed.sort((a, b) {
    final byTime = (a.$2.at ?? DateTime(0)).compareTo(b.$2.at ?? DateTime(0));
    return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// What a rider reports handing to the depot for one business day.
///
/// [varianceFcfa] is stamped when the handover is confirmed (by the database
/// trigger in production), so correcting an order later never rewrites the
/// difference the depot and the rider agreed on.
class CashHandover {
  const CashHandover({
    this.id = '',
    required this.riderId,
    required this.day,
    required this.amountFcfa,
    this.varianceFcfa = 0,
    int? dueFcfa,
    this.orderCount = 0,
    this.note = '',
    this.adjustments = const <CashHandoverAdjustment>[],
    this.confirmedAt,
  }) : dueFcfa = dueFcfa ?? amountFcfa - varianceFcfa;

  /// The row's id, when it was read from the database. A correction is filed
  /// against it; a handover parsed from the rider's day RPC carries none and
  /// never needs one.
  final String id;

  final String riderId;
  final DateTime day;

  /// Cash the rider said they handed over, as filed. A correction signed later
  /// is kept apart in [adjustments] and read through [settledAmountFcfa], so
  /// the receipt still shows what the rider confirmed.
  final int amountFcfa;

  /// Handed over minus cash due on the day: negative is short, positive is
  /// over, zero is balanced. Recorded once, at confirmation.
  final int varianceFcfa;

  /// The cash due the variance was measured against, stamped with the variance
  /// when the handover is confirmed.
  ///
  /// A later order correction moves the day's live due but not this, which is
  /// what [CashPosition.dueDrifted] reports. A row read without the column
  /// falls back to `amount - variance`, the same number by construction, so a
  /// handover built from its stamped figures is never short of a due.
  final int dueFcfa;

  /// Cash deliveries the due was computed from.
  final int orderCount;
  final String note;

  /// Corrections the depot signed after confirmation, oldest first. Empty
  /// until someone fixes a mistyped amount.
  final List<CashHandoverAdjustment> adjustments;

  final DateTime? confirmedAt;

  bool get isAdjusted => adjustments.isNotEmpty;

  /// Net change the depot signed onto the filed amount.
  int get adjustedFcfa =>
      adjustments.fold(0, (sum, row) => sum + row.deltaFcfa);

  /// What the depot holds: the amount the rider filed, corrected.
  int get settledAmountFcfa => amountFcfa + adjustedFcfa;

  /// [varianceFcfa] moved by the same corrections, so it still equals
  /// `settledAmountFcfa - dueFcfa` after a correction.
  int get settledVarianceFcfa => varianceFcfa + adjustedFcfa;

  /// The receipt with one more correction signed onto it, or null when there
  /// is nothing to file: a negative amount, a reason under four characters, or
  /// an amount that changes nothing. Those are the rules the database function
  /// `adjust_cash_handover` enforces, so a mock files a correction exactly as
  /// production does — the filed amount stays, the difference goes beside it.
  CashHandover? corrected(int amount, String reason, {String? by}) {
    final trimmed = reason.trim();
    final delta = amount - settledAmountFcfa;
    if (amount < 0 || trimmed.length < 4 || delta == 0) return null;
    return CashHandover(
      id: id,
      riderId: riderId,
      day: day,
      amountFcfa: amountFcfa,
      varianceFcfa: varianceFcfa,
      dueFcfa: dueFcfa,
      orderCount: orderCount,
      note: note,
      adjustments: [
        ...adjustments,
        CashHandoverAdjustment(
          deltaFcfa: delta,
          reason: trimmed,
          at: DateTime.now(),
          by: by,
        ),
      ],
      confirmedAt: confirmedAt,
    );
  }

  factory CashHandover.fromJson(Map<String, dynamic> json) => CashHandover(
    id: json['id'] as String? ?? '',
    riderId: json['rider_id'] as String? ?? '',
    day: _parseDay(json['business_date']),
    amountFcfa: (json['amount_fcfa'] as num?)?.toInt() ?? 0,
    varianceFcfa: (json['variance_fcfa'] as num?)?.toInt() ?? 0,
    dueFcfa: (json['due_fcfa'] as num?)?.toInt(),
    orderCount: (json['order_count'] as num?)?.toInt() ?? 0,
    note: json['note'] as String? ?? '',
    adjustments: _adjustmentsFrom(json['adjustments']),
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

  /// What the depot holds for the day: the amount filed, plus any correction
  /// the depot signed onto it.
  int get handedOverFcfa => handover?.settledAmountFcfa ?? 0;

  /// Handed over minus due: negative is short, positive is over.
  int get varianceFcfa => handover?.settledVarianceFcfa ?? -cashDueFcfa;

  /// The due the handover was stamped against. Read only when [isConfirmed].
  int get confirmedDueFcfa => handover?.dueFcfa ?? 0;

  /// The due this line books against: the stamped one once confirmed, the live
  /// one while the rider is still to hand over.
  int get bookedDueFcfa => isConfirmed ? confirmedDueFcfa : cashDueFcfa;

  /// True when the day's due has moved since the handover was confirmed.
  ///
  /// An order corrected after the rider handed the cash over changes the live
  /// due but not the stamped variance, so the three figures no longer describe
  /// one agreement; this is what makes that visible instead of wrong-looking.
  bool get dueDrifted => isConfirmed && confirmedDueFcfa != cashDueFcfa;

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

  /// `rider_cash_day()` returns one row: the business day it counted, the
  /// day's due, any handover and the variance the server recorded at
  /// confirmation.
  ///
  /// The day is the server's; the client never decides which day to file a
  /// handover against.
  factory RiderCashDay.fromRpc(Map<String, dynamic> row) {
    final day = _parseDay(row['business_date']);
    return RiderCashDay(
      day: day,
      cashDueFcfa: (row['cash_due_fcfa'] as num?)?.toInt() ?? 0,
      cashOrders: (row['cash_orders'] as num?)?.toInt() ?? 0,
      handover: row['handed_over_fcfa'] == null
          ? null
          : CashHandover(
              riderId: row['rider_id'] as String? ?? '',
              day: day,
              amountFcfa: (row['handed_over_fcfa'] as num?)?.toInt() ?? 0,
              varianceFcfa: (row['variance_fcfa'] as num?)?.toInt() ?? 0,
              dueFcfa: (row['due_fcfa'] as num?)?.toInt(),
              orderCount: (row['cash_orders'] as num?)?.toInt() ?? 0,
              adjustments: _adjustmentsFrom(row['adjustments']),
              confirmedAt: DateTime.tryParse(
                row['confirmed_at'] as String? ?? '',
              ),
            ),
    );
  }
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

  /// The day's due: each confirmed handover's stamped due, plus the live due of
  /// the riders still to hand over and the cash with no rider.
  ///
  /// Summing the live due instead would move the depot's total when an order is
  /// corrected after the cash was agreed, while the variance stayed stamped, so
  /// a drifted day would stop adding up at the top of the report.
  int get totalDueFcfa =>
      lines.fold(0, (sum, line) => sum + line.bookedDueFcfa) +
      unassignedDueFcfa;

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
  /// Only delivered cash-on-delivery orders count, on the day they were
  /// delivered; mobile-money orders are already settled by the gateway.
  /// Delivered cash with no assigned rider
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
      if (!isSameCashDay(orderCashDay(order), target)) continue;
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
