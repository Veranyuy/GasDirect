import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/order.dart';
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

  Future<Rider> rider();

  /// Every rider on shift, so dispatch can choose instead of being limited
  /// to the first row.
  Future<List<Rider>> riders() async => [await rider()];

  Future<Order> updateStatus(Order order, OrderStatus status);

  Future<Order> assignRider(Order order, Rider rider);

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
  Future<Rider> rider() async {
    final riders = await this.riders();
    if (riders.isEmpty) throw StateError('No riders on shift');
    return riders.first;
  }

  @override
  Future<List<Rider>> riders() async {
    final rows = await _db
        .from('riders')
        .select()
        .order('full_name', ascending: true);
    return [for (final row in rows) riderFromRow(row)];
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
  Future<Order> assignRider(Order order, Rider rider) async {
    final row = await _db
        .from('orders')
        .update({'rider_id': rider.id})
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
  Future<Rider> rider() async => throw StateError('GazDirect is offline');

  @override
  Future<List<Rider>> riders() async => throw StateError('GazDirect is offline');

  @override
  Future<Order> updateStatus(Order order, OrderStatus status) async =>
      throw StateError('GazDirect is offline');

  @override
  Future<Order> assignRider(Order order, Rider rider) async =>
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
        _riders = List.of(riders ?? [initialRider]),
        _rider = riders != null && riders.isNotEmpty ? riders.first : initialRider;

  final String pin;
  final List<Order> _orders;
  final List<Rider> _riders;
  Rider _rider;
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
  Future<Rider> rider() async => _rider;

  @override
  Future<List<Rider>> riders() async => List.of(_riders);

  @override
  Future<Order> updateStatus(Order order, OrderStatus status) async {
    final updated = order.copyWith(status: status, rider: order.rider ?? _rider);
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index >= 0) {
      _orders[index] = updated;
    } else {
      _orders.add(updated);
    }
    return updated;
  }

  @override
  Future<Order> assignRider(Order order, Rider rider) async {
    final updated = order.copyWith(rider: rider);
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
    _rider = rider.copyWith(
      latitude: latitude,
      longitude: longitude,
      isOnline: isOnline,
    );
    debugPrint('GazDirect: mock rider at $latitude, $longitude');
    return _rider;
  }
}
