import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/order.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import 'order_mapper.dart';

/// A live `orders` change for one order.
class OrderStatusEvent {
  const OrderStatusEvent({
    required this.orderId,
    required this.status,
    this.rider,
    this.paymentStatus,
    this.isTracked,
    this.rawStatus,
    this.declineCode,
    this.declineNote,
    this.declinedAt,
  });

  final String orderId;
  final OrderStatus status;

  /// The stored `orders.order_status` string. [OrderStatus] folds `confirming`
  /// and `confirmed` together, but the customer has to tell "waiting for the
  /// depot" from "accepted by the depot".
  final String? rawStatus;

  /// `orders.decline_code`, when the depot declined the order.
  final String? declineCode;
  final String? declineNote;
  final DateTime? declinedAt;

  /// `orders.is_tracked` from the same broadcast; null on an older payload.
  final bool? isTracked;

  /// Server-owned payment state, present on payment-only broadcasts too.
  final PaymentStatus? paymentStatus;

  /// Assigned rider (with the latest GPS fix) when the row names one.
  final Rider? rider;
}

/// A change published to a depot or rider inbox topic.
class OrderAlertEvent {
  const OrderAlertEvent({
    required this.orderId,
    required this.status,
    this.isNew = false,
    this.riderAssigned = false,
  });

  final String orderId;
  final OrderStatus status;

  /// True on the insert broadcast: a brand-new order.
  final bool isNew;

  /// True when this change put the order on this rider.
  final bool riderAssigned;
}

/// A live `riders` GPS fix.
class RiderFix {
  const RiderFix({
    required this.riderId,
    required this.latitude,
    required this.longitude,
    required this.isOnline,
  });

  final String riderId;
  final double latitude;
  final double longitude;
  final bool isOnline;
}

/// A new order announced to the dispatch console.
class IncomingOrder {
  const IncomingOrder({
    required this.orderId,
    required this.neighborhood,
    required this.city,
    required this.totalFcfa,
  });

  final String orderId;
  final String neighborhood;
  final String city;
  final int totalFcfa;
}

/// Realtime boundary so screens and [AppState] never touch a socket directly.
abstract class OrderFeed {
  const OrderFeed();

  Stream<OrderStatusEvent> watchOrder(String orderId);

  Stream<RiderFix> watchRider(String riderId);

  /// Orders for one depot: a new order or any status change. A feed without
  /// inbox topics simply never alerts, so test doubles stay small.
  Stream<OrderAlertEvent> watchDepot(String distributorId) =>
      const Stream<OrderAlertEvent>.empty();

  /// Deliveries assigned to one rider: assignment or status change.
  Stream<OrderAlertEvent> watchRiderOrders(String riderId) =>
      const Stream<OrderAlertEvent>.empty();

  /// Every newly placed order (ops visibility only).
  Stream<IncomingOrder> incomingOrders();

  Future<void> dispose();
}

/// Offline/demo feed: no events, so the app behaves like a static snapshot.
class SilentOrderFeed extends OrderFeed {
  const SilentOrderFeed();

  @override
  Stream<OrderStatusEvent> watchOrder(String orderId) =>
      Stream<OrderStatusEvent>.empty();

  @override
  Stream<RiderFix> watchRider(String riderId) => Stream<RiderFix>.empty();

  @override
  Stream<IncomingOrder> incomingOrders() => Stream<IncomingOrder>.empty();

  @override
  Future<void> dispose() async {}
}

/// Unwraps a Realtime broadcast message.
///
/// `onBroadcast` hands over the whole envelope
/// (`{type, event, payload}`); some client versions pass the inner payload
/// directly. Both shapes resolve to the data the triggers sent.
Map<String, dynamic> broadcastPayload(Map<String, dynamic> message) {
  final inner = message['payload'];
  if (inner is Map) return Map<String, dynamic>.from(inner);
  return message;
}

/// Subscribes to the database triggers' public broadcast topics.
///
/// Postgres changes are published on `supabase_realtime`, but anonymous guest
/// rows are protected by an `x-guest-id` header policy that Realtime's RLS
/// check cannot see. The `orders_broadcast` / `riders_broadcast` triggers
/// therefore fan the same changes out to capability topics:
/// `order:<uuid>`, `rider:<uuid>` and `dispatch`. Riders are dispatch-only in
/// the database; the order payload carries the same safe fields returned by
/// `guest_order_rider` and deliberately omits the rider's phone number.
class SupabaseOrderFeed implements OrderFeed {
  SupabaseOrderFeed({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final Set<RealtimeChannel> _channels = {};

  RealtimeChannel _open(String topic) {
    final channel = _client.channel(topic);
    _channels.add(channel);
    return channel;
  }

  Future<void> _close(RealtimeChannel channel) async {
    _channels.remove(channel);
    try {
      await channel.unsubscribe();
      await _client.removeChannel(channel);
    } catch (error) {
      debugPrint('GazDirect: realtime unsubscribe failed ($error)');
    }
  }

  @override
  Stream<OrderStatusEvent> watchOrder(String orderId) {
    final controller = StreamController<OrderStatusEvent>.broadcast();
    final channel = _open('order:$orderId');
    channel.onBroadcast(
      event: 'order_changed',
      callback: (message) {
        if (controller.isClosed) return;
        final payload = broadcastPayload(message);
        final rawStatus = payload['status'] as String?;
        controller.add(
          OrderStatusEvent(
            orderId: orderId,
            status: OrderStatus.fromId(rawStatus),
            rawStatus: rawStatus,
            rider: riderFromBroadcast(payload['rider']),
            isTracked: payload['is_tracked'] as bool?,
            declineCode: payload['decline_code'] as String?,
            declineNote: payload['decline_note'] as String?,
            declinedAt: DateTime.tryParse(
              payload['declined_at'] as String? ?? '',
            ),
            paymentStatus: payload['payment_status'] is String
                ? PaymentStatus.fromId(payload['payment_status'] as String)
                : null,
          ),
        );
      },
    ).subscribe();
    controller.onCancel = () => _close(channel);
    return controller.stream;
  }

  @override
  Stream<RiderFix> watchRider(String riderId) {
    final controller = StreamController<RiderFix>.broadcast();
    final channel = _open('rider:$riderId');
    channel.onBroadcast(
      event: 'rider_location',
      callback: (message) {
        final payload = broadcastPayload(message);
        final lat = (payload['latitude'] as num?)?.toDouble();
        final lng = (payload['longitude'] as num?)?.toDouble();
        if (controller.isClosed || lat == null || lng == null) return;
        controller.add(
          RiderFix(
            riderId: riderId,
            latitude: lat,
            longitude: lng,
            isOnline: payload['is_online'] as bool? ?? true,
          ),
        );
      },
    ).subscribe();
    controller.onCancel = () => _close(channel);
    return controller.stream;
  }

  /// Both inbox topics share one shape; only the topic and event name differ.
  Stream<OrderAlertEvent> _inbox(String topic, String event) {
    final controller = StreamController<OrderAlertEvent>.broadcast();
    final channel = _open(topic);
    channel.onBroadcast(
      event: event,
      callback: (message) {
        if (controller.isClosed) return;
        final payload = broadcastPayload(message);
        final id = payload['order_id'] as String?;
        if (id == null) return;
        controller.add(
          OrderAlertEvent(
            orderId: id,
            status: OrderStatus.fromId(payload['status'] as String?),
            isNew: payload['is_new'] as bool? ?? false,
            riderAssigned: payload['rider_assigned'] as bool? ?? false,
          ),
        );
      },
    ).subscribe();
    controller.onCancel = () => _close(channel);
    return controller.stream;
  }

  @override
  Stream<OrderAlertEvent> watchDepot(String distributorId) =>
      _inbox('depot:$distributorId', 'depot_order');

  @override
  Stream<OrderAlertEvent> watchRiderOrders(String riderId) =>
      _inbox('rider-orders:$riderId', 'rider_order');

  @override
  Stream<IncomingOrder> incomingOrders() {
    final controller = StreamController<IncomingOrder>.broadcast();
    final channel = _open('dispatch');
    channel.onBroadcast(
      event: 'dispatch_order',
      callback: (message) {
        final payload = broadcastPayload(message);
        final id = payload['order_id'] as String?;
        if (controller.isClosed || id == null) return;
        controller.add(
          IncomingOrder(
            orderId: id,
            neighborhood: payload['neighborhood'] as String? ?? '',
            city: payload['city'] as String? ?? '',
            totalFcfa: (payload['total_fcfa'] as num?)?.toInt() ?? 0,
          ),
        );
      },
    ).subscribe();
    controller.onCancel = () => _close(channel);
    return controller.stream;
  }

  @override
  Future<void> dispose() async {
    final channels = List.of(_channels);
    for (final channel in channels) {
      await _close(channel);
    }
  }
}
