import 'order.dart';

/// Which side of a delivery an alert is for.
enum OrderAudience { customer, depot, rider }

/// The change an alert announces.
///
/// Kept apart from [OrderStatus] because the depot also hears about a brand-new
/// order — an insert, not a status change — and the rider about an assignment.
enum OrderAlertKind {
  placed,
  confirmed,
  pickedUp,
  onTheWay,
  arrived,
  delivered,
  cancelled,

  /// The depot turned the order down before dispatch, with a reason.
  declined,
  assigned;

  /// The alert for a status change, or null for a status nobody is alerted
  /// about: `pending` is the row's first state, not a change.
  static OrderAlertKind? forStatus(OrderStatus status) => switch (status) {
    OrderStatus.pending => null,
    OrderStatus.confirmed => confirmed,
    OrderStatus.pickedUp => pickedUp,
    OrderStatus.enRoute => onTheWay,
    OrderStatus.arrived => arrived,
    OrderStatus.delivered => delivered,
    OrderStatus.cancelled => cancelled,
  };
}

/// One in-app alert about an order.
///
/// Ephemeral on purpose: it exists to raise a snackbar on the surface that is
/// open, and the push channel can mirror the same kinds later.
class OrderAlert {
  const OrderAlert({
    required this.orderId,
    required this.code,
    required this.audience,
    required this.kind,
    required this.at,
  });

  final String orderId;

  /// Customer-facing `GD-XXXXXX` code.
  final String code;
  final OrderAudience audience;
  final OrderAlertKind kind;
  final DateTime at;

  /// Identity used to drop a realtime frame that repeats an announced change.
  String get id => '$orderId:${audience.name}:${kind.name}';
}
