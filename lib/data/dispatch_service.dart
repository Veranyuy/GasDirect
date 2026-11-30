import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import 'order_mapper.dart';

class DispatchAuth {
  const DispatchAuth({required this.token, required this.expiresIn});

  final String token;
  final Duration expiresIn;
}

/// Operations/rider console boundary.
///
/// The PIN is verified inside Postgres; the returned token is sent as
/// `x-dispatch-token` and the RLS policies accept writes only with it.
abstract class DispatchGateway {
  bool get isSignedIn;

  Future<DispatchAuth> signIn(String pin);

  Future<void> signOut();

  Future<List<Order>> activeOrders();

  /// Every rider on shift, so dispatch can choose instead of being limited
  /// to the first row.
  Future<List<Rider>> riders();

  Future<Order> updateStatus(Order order, OrderStatus status);

  /// Assigns [rider] and, unless [isTracked] is given explicitly, mirrors the
  /// rider's mode onto the order: a phone-call-only rider turns live GPS off.
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked});

  Future<Rider> updateRiderPosition(
    Rider rider, {
    required double latitude,
    required double longitude,
    bool? isOnline,
  });
}

class SupabaseDispatchGateway implements DispatchGateway {
  SupabaseDispatchGateway({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  SupabaseClient? _dispatch;

  @override
  bool get isSignedIn => _dispatch != null;

  SupabaseClient get _db {
    final dispatch = _dispatch;
    if (dispatch == null) {
      throw StateError('Dispatch session is locked');
    }
    return dispatch;
  }

  @override
  Future<DispatchAuth> signIn(String pin) async {
    final result = await _client.rpc(
      'dispatch_login',
      params: {'p_pin': pin},
    );
    final payload = Map<String, dynamic>.from(result as Map);
    final token = payload['token'] as String;
    _dispatch = SupabaseClient(
      SupabaseConfig.url,
      SupabaseConfig.publishableKey,
      headers: {'x-dispatch-token': token},
    );
    return DispatchAuth(
      token: token,
      expiresIn: Duration(
        seconds: (payload['expires_in'] as num?)?.toInt() ?? 43200,
      ),
    );
  }

  @override
  Future<void> signOut() async {
    final dispatch = _dispatch;
    _dispatch = null;
    dispatch?.dispose();
  }

  @override
  Future<List<Order>> activeOrders() async {
    final rows = await _db
        .from('orders')
        .select(dispatchOrderSelect)
        .inFilter('order_status', const [
          'pending',
          'confirming',
          'confirmed',
          'picked_up',
          'en_route',
          'on_the_way',
          'in_transit',
          'arrived',
        ])
        .order('created_at', ascending: false);
    return [for (final row in rows) orderFromRow(row)];
  }

  @override
  Future<List<Rider>> riders() async {
    // Only approved riders can take a delivery; a pending application is an
    // admin-panel decision, not a dispatch option.
    try {
      final rows = await _db
          .from('riders')
          .select()
          .eq('approval_status', 'approved')
          .order('full_name', ascending: true);
      return [for (final row in rows) riderFromRow(row)];
    } on PostgrestException catch (error) {
      // A project that has not run the rider-registration migration yet has no
      // approval column. Its roster was approved by definition, and the ops
      // console must keep working either way.
      if (error.code != '42703') rethrow;
      final rows = await _db
          .from('riders')
          .select()
          .order('full_name', ascending: true);
      return [for (final row in rows) riderFromRow(row)];
    }
  }

  @override
  Future<Order> updateStatus(Order order, OrderStatus status) async {
    final row = await _db
        .from('orders')
        .update({'order_status': status.id})
        .eq('id', order.id)
        .select(dispatchOrderSelect)
        .single();
    return orderFromRow(row);
  }

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async {
    final row = await _db
        .from('orders')
        .update({
          'rider_id': rider.id,
          'is_tracked': ?isTracked,
        })
        .eq('id', order.id)
        .select(dispatchOrderSelect)
        .single();
    return orderFromRow(row);
  }

  @override
  Future<Rider> updateRiderPosition(
    Rider rider, {
    required double latitude,
    required double longitude,
    bool? isOnline,
  }) async {
    final row = await _db
        .from('riders')
        .update({
          'current_lat': latitude,
          'current_lng': longitude,
          'is_online': ?isOnline,
        })
        .eq('id', rider.id)
        .select()
        .single();
    return riderFromRow(row);
  }
}

/// Release fallback when Supabase could not be reached at startup.
class UnavailableDispatchGateway implements DispatchGateway {
  const UnavailableDispatchGateway();

  @override
  bool get isSignedIn => false;

  @override
  Future<DispatchAuth> signIn(String pin) async =>
      throw StateError('GazDirect is offline');

  @override
  Future<void> signOut() async {}

  @override
  Future<List<Order>> activeOrders() async =>
      throw StateError('GazDirect is offline');

  @override
  Future<List<Rider>> riders() async => throw StateError('GazDirect is offline');

  @override
  Future<Order> updateStatus(Order order, OrderStatus status) async =>
      throw StateError('GazDirect is offline');

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async =>
      throw StateError('GazDirect is offline');

  @override
  Future<Rider> updateRiderPosition(
    Rider rider, {
    required double latitude,
    required double longitude,
    bool? isOnline,
  }) async =>
      throw StateError('GazDirect is offline');
}

/// In-memory dispatch used by tests and offline demos (PIN 2370).
class MockDispatchGateway implements DispatchGateway {
  MockDispatchGateway({
    List<Order>? orders,
    Rider initialRider = demoRider,
    List<Rider>? riders,
    this.pin = '2370',
  })  : _orders = List.of(orders ?? const <Order>[]),
        _riders = List.of(
          riders == null || riders.isEmpty ? [initialRider] : riders,
        );

  final String pin;
  final List<Order> _orders;

  /// The roster doubles as the console's current rider: the first row is the
  /// one a status advance falls back to, like the console's default rider.
  final List<Rider> _riders;
  bool _signedIn = false;

  @override
  bool get isSignedIn => _signedIn;

  @override
  Future<DispatchAuth> signIn(String pin) async {
    if (pin != this.pin) {
      throw StateError('invalid dispatch pin');
    }
    _signedIn = true;
    return const DispatchAuth(token: 'mock', expiresIn: Duration(hours: 12));
  }

  @override
  Future<void> signOut() async {
    _signedIn = false;
  }

  @override
  Future<List<Order>> activeOrders() async =>
      _orders.where((order) => order.status.isActive).toList();

  @override
  Future<List<Rider>> riders() async => List.of(_riders);

  @override
  Future<Order> updateStatus(Order order, OrderStatus status) async {
    // The live trigger `orders_settle_cash` marks the cash collected when the
    // delivery closes; the mock does the same so offline demos agree.
    final settlesCash = status == OrderStatus.delivered &&
        order.status != OrderStatus.delivered &&
        order.paymentMethod == PaymentMethod.cashOnDelivery;
    final updated = order.copyWith(
      status: status,
      rider: order.rider ?? _riders.first,
      deliveredAt:
          status == OrderStatus.delivered && order.status != OrderStatus.delivered
              ? DateTime.now()
              : null,
      paymentStatus: settlesCash ? PaymentStatus.paid : null,
    );
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index >= 0) {
      _orders[index] = updated;
    } else {
      _orders.add(updated);
    }
    return updated;
  }

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async {
    // The database mirrors `riders.uses_app` on assignment; the mock does the
    // same so rider mode and phone dispatch behave identically offline.
    final updated = order.copyWith(
      rider: rider,
      riderId: rider.id,
      isTracked: isTracked ?? rider.usesApp,
    );
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index >= 0) {
      _orders[index] = updated;
    } else {
      _orders.add(updated);
    }
    return updated;
  }

  @override
  Future<Rider> updateRiderPosition(
    Rider rider, {
    required double latitude,
    required double longitude,
    bool? isOnline,
  }) async {
    final updated = rider.copyWith(
      latitude: latitude,
      longitude: longitude,
      isOnline: isOnline,
    );
    final index = _riders.indexWhere((row) => row.id == rider.id);
    if (index >= 0) _riders[index] = updated;
    debugPrint('GazDirect: mock rider at $latitude, $longitude');
    return updated;
  }
}
