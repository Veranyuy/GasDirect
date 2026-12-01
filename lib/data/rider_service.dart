import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash_reconciliation.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import '../utils/payment_phone.dart';
import 'order_mapper.dart';

/// Why a rider application or a rider action was refused.
enum RiderFailure {
  /// The device has no signed-in account, so there is nothing to link to.
  notSignedIn,

  /// This account already has a rider row.
  alreadyRegistered,

  /// A field is missing or a phone number is malformed.
  invalid,

  /// The rider is pending, rejected or suspended: no workspace yet.
  notApproved,

  /// The server accepted the request but refused the change itself, for
  /// example `orders_enforce_flow` rejecting a status the order cannot move to
  /// from where it actually is. Retrying will not help until the order and the
  /// screen agree again.
  rejected,

  /// The request never reached Supabase, or was refused for another reason.
  unavailable,
}

class RiderException implements Exception {
  const RiderException(this.failure);

  final RiderFailure failure;

  @override
  String toString() => 'RiderException($failure)';
}

/// What the "Become a Dispatch Rider" form collects.
class RiderApplication {
  const RiderApplication({
    required this.fullName,
    required this.phone,
    required this.city,
    required this.vehicleType,
    required this.plateNumber,
    required this.idNumber,
    required this.usesApp,
    this.distributorId = '',
  });

  final String fullName;
  final String phone;

  /// The town the rider delivers in.
  final String city;

  /// `motorbike` or `tricycle`.
  final String vehicleType;
  final String plateNumber;
  final String idNumber;

  /// True for the smartphone app, false for phone-call dispatch.
  final bool usesApp;

  /// The depot in the rider's own city that they applied to join.
  final String distributorId;
}

/// The rider's own end-of-day tally shown above the job list.
class DailyCod {
  const DailyCod({this.deliveries = 0, this.cashFcfa = 0});

  final int deliveries;
  final int cashFcfa;
}

/// Rider boundary: the signed-in applicant's profile and, once approved, the
/// deliveries assigned to them.
///
/// Every call runs as the Supabase user, so the database policies — not the UI
/// — decide whether an application may be created and which orders a rider can
/// see or advance.
abstract class RiderGateway {
  /// The signed-in account's rider row, or null when they have not applied.
  Future<Rider?> myProfile();

  /// Creates the one application this account may have; it always lands as
  /// `pending`. Throws [RiderException].
  Future<Rider> apply(RiderApplication application);

  /// Active deliveries assigned to the approved rider.
  Future<List<Order>> jobs();

  /// Moves [order] one step forward. The last step closes the delivery, so the
  /// cash is recorded collected exactly like the dispatch console does.
  Future<Order> advance(Order order);

  Future<void> setOnline(bool isOnline);

  /// Writes the rider's live position while they carry a delivery. Called from
  /// the background tracker, so failures stay quiet and the next fix retries.
  Future<void> updatePosition({
    required String riderId,
    required double latitude,
    required double longitude,
  });

  Future<DailyCod> todaySummary();

  /// The rider's own cash due today and the handover they confirmed for it.
  Future<RiderCashDay> cashDay();

  /// Records today's handover. The server stamps the business day, the day's
  /// due and the difference as the variance, so the client only sends the
  /// amount and never decides which day it is.
  Future<CashHandover> confirmCashHandover({
    required int amountFcfa,
    String? note,
  });
}

class SupabaseRiderGateway implements RiderGateway {
  SupabaseRiderGateway({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _uid {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const RiderException(RiderFailure.notSignedIn);
    return uid;
  }

  @override
  Future<Rider?> myProfile() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return null;
    final rows = await _client
        .from('riders')
        .select()
        .eq('user_id', uid)
        .limit(1);
    if (rows.isEmpty) return null;
    return riderFromRow(rows.first);
  }

  @override
  Future<Rider> apply(RiderApplication application) async {
    final uid = _uid;
    final name = application.fullName.trim();
    final plate = application.plateNumber.trim().toUpperCase();
    final idNumber = application.idNumber.trim();
    final digits = PaymentPhone.normalize(application.phone);

    if (name.length < 2 ||
        !PaymentPhone.isCameroonNumber(digits) ||
        plate.isEmpty ||
        idNumber.isEmpty) {
      throw const RiderException(RiderFailure.invalid);
    }

    try {
      final row = await _client
          .from('riders')
          .insert({
            'user_id': uid,
            'full_name': name,
            'phone': '+237$digits',
            'city': application.city,
            'vehicle_type': application.vehicleType,
            'bike_plate': plate,
            'plate_number': plate,
            'id_number': idNumber,
            'uses_app': application.usesApp,
            if (application.distributorId.isNotEmpty)
              'distributor_id': application.distributorId,
            'approval_status': 'pending',
            'is_online': false,
          })
          .select()
          .single();
      return riderFromRow(row);
    } on PostgrestException catch (error) {
      debugPrint('GazDirect: rider application refused (${error.code})');
      throw RiderException(switch (error.code) {
        '23505' => RiderFailure.alreadyRegistered,
        '42501' => RiderFailure.notSignedIn,
        '22000' || '23514' => RiderFailure.invalid,
        _ => RiderFailure.unavailable,
      });
    } catch (error) {
      debugPrint('GazDirect: rider application failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }

  @override
  Future<List<Order>> jobs() async {
    try {
      final result = await _client.rpc('rider_jobs');
      if (result is! List) return const [];
      return [
        for (final row in result)
          if (row is Map) orderFromRiderJob(Map<String, dynamic>.from(row)),
      ];
    } catch (error) {
      debugPrint('GazDirect: rider jobs failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }

  @override
  Future<Order> advance(Order order) async {
    try {
      switch (order.status) {
        case OrderStatus.pending:
          // Dispatch may hand over an order it never confirmed, and
          // `orders_enforce_flow` accepts only one step per write, so confirm
          // this order on the way to picking it up.
          final confirmed = await _step(order, OrderStatus.confirmed);
          return await _step(confirmed, OrderStatus.pickedUp);
        case OrderStatus.confirmed:
          return await _step(order, OrderStatus.pickedUp);
        case OrderStatus.pickedUp:
          return await _step(order, OrderStatus.enRoute);
        case OrderStatus.enRoute:
          // `orders_enforce_flow` accepts one step at a time.
          final arrived = await _step(order, OrderStatus.arrived);
          return await _close(arrived);
        case OrderStatus.arrived:
          return await _close(order);
        case OrderStatus.delivered:
        case OrderStatus.cancelled:
          return order;
      }
    } on RiderException {
      rethrow;
    } on PostgrestException catch (error) {
      debugPrint('GazDirect: rider step refused (${error.code})');
      throw RiderException(switch (error.code) {
        '22000' || '23514' || 'P0001' => RiderFailure.rejected,
        '42501' => RiderFailure.notApproved,
        _ => RiderFailure.unavailable,
      });
    } catch (error) {
      debugPrint('GazDirect: rider step failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }

  Future<Order> _step(Order order, OrderStatus target) async {
    final rows = await _client
        .from('orders')
        .update({'order_status': target.id})
        .eq('id', order.id)
        .select('order_status');
    if (rows.isEmpty) throw const RiderException(RiderFailure.notApproved);
    return order.copyWith(status: target, rawStatus: target.id);
  }

  Future<Order> _close(Order order) async {
    final rows = await _client
        .from('orders')
        .update({'order_status': 'delivered'})
        .eq('id', order.id)
        .select('order_status');
    if (rows.isEmpty) throw const RiderException(RiderFailure.notApproved);
    return order.copyWith(
      status: OrderStatus.delivered,
      rawStatus: 'delivered',
      deliveredAt: DateTime.now(),
      // Matches the `orders_settle_cash` trigger on the server.
      paymentStatus: order.paymentMethod == PaymentMethod.cashOnDelivery
          ? PaymentStatus.paid
          : order.paymentStatus,
    );
  }

  @override
  Future<void> setOnline(bool isOnline) async {
    final uid = _uid;
    try {
      await _client
          .from('riders')
          .update({'is_online': isOnline})
          .eq('user_id', uid);
    } catch (error) {
      debugPrint('GazDirect: rider availability failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }

  @override
  Future<void> updatePosition({
    required String riderId,
    required double latitude,
    required double longitude,
  }) async {
    final uid = _uid;
    try {
      // RLS restricts the write to the rider's own row.
      await _client
          .from('riders')
          .update({'current_lat': latitude, 'current_lng': longitude})
          .eq('id', riderId)
          .eq('user_id', uid);
    } catch (error) {
      debugPrint('GazDirect: rider position failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }

  @override
  Future<DailyCod> todaySummary() async {
    try {
      final result = await _client.rpc('rider_day_summary');
      if (result is! List || result.isEmpty) return const DailyCod();
      final row = Map<String, dynamic>.from(result.first as Map);
      return DailyCod(
        deliveries: (row['delivered_count'] as num?)?.toInt() ?? 0,
        cashFcfa: (row['cash_collected_fcfa'] as num?)?.toInt() ?? 0,
      );
    } catch (error) {
      debugPrint('GazDirect: rider day summary failed ($error)');
      return const DailyCod();
    }
  }

  @override
  Future<RiderCashDay> cashDay() async {
    if (_client.auth.currentUser == null) {
      throw const RiderException(RiderFailure.notSignedIn);
    }
    try {
      final result = await _client.rpc('rider_cash_day');
      if (result is! List || result.isEmpty) {
        return RiderCashDay(day: businessDayOf(DateTime.now()));
      }
      return RiderCashDay.fromRpc(
        Map<String, dynamic>.from(result.first as Map),
      );
    } catch (error) {
      debugPrint('GazDirect: rider cash day failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }

  @override
  Future<CashHandover> confirmCashHandover({
    required int amountFcfa,
    String? note,
  }) async {
    if (amountFcfa < 0) throw const RiderException(RiderFailure.invalid);
    final uid = _uid;
    try {
      final riderRows = await _client
          .from('riders')
          .select('id')
          .eq('user_id', uid)
          .limit(1);
      if (riderRows.isEmpty) {
        throw const RiderException(RiderFailure.notApproved);
      }
      // No `business_date`: the column defaults to the day the server records
      // the row, so a phone on the wrong day cannot file it against another.
      final row = await _client
          .from('cash_handovers')
          .insert({
            'rider_id': riderRows.first['id'],
            'amount_fcfa': amountFcfa,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          })
          .select()
          .single();
      return CashHandover.fromJson(Map<String, dynamic>.from(row));
    } on RiderException {
      rethrow;
    } on PostgrestException catch (error) {
      debugPrint('GazDirect: cash handover refused (${error.code})');
      throw RiderException(switch (error.code) {
        '23505' => RiderFailure.rejected,
        '42501' => RiderFailure.notApproved,
        '22000' || '23514' => RiderFailure.invalid,
        _ => RiderFailure.unavailable,
      });
    } catch (error) {
      debugPrint('GazDirect: cash handover failed ($error)');
      throw const RiderException(RiderFailure.unavailable);
    }
  }
}

/// Release fallback when Supabase never initialised.
class UnavailableRiderGateway implements RiderGateway {
  const UnavailableRiderGateway();

  Never _unavailable() => throw const RiderException(RiderFailure.unavailable);

  @override
  Future<Rider?> myProfile() async => null;

  @override
  Future<Rider> apply(RiderApplication application) async => _unavailable();

  @override
  Future<List<Order>> jobs() async => _unavailable();

  @override
  Future<Order> advance(Order order) async => _unavailable();

  @override
  Future<void> setOnline(bool isOnline) async => _unavailable();

  @override
  Future<void> updatePosition({
    required String riderId,
    required double latitude,
    required double longitude,
  }) async =>
      _unavailable();

  @override
  Future<DailyCod> todaySummary() async => _unavailable();

  @override
  Future<RiderCashDay> cashDay() async => _unavailable();

  @override
  Future<CashHandover> confirmCashHandover({
    required int amountFcfa,
    String? note,
  }) async =>
      _unavailable();
}

/// In-memory rider backend for tests and offline demos.
class MockRiderGateway implements RiderGateway {
  MockRiderGateway({
    this.profile,
    List<Order>? orders,
    this.summary,
    List<CashHandover>? handovers,
  })  : _orders = List.of(orders ?? const <Order>[]),
        _handovers = List.of(handovers ?? const <CashHandover>[]);

  Rider? profile;
  final List<Order> _orders;
  final List<CashHandover> _handovers;
  final DailyCod? summary;
  int _sequence = 0;

  void _requireApproved() {
    final rider = profile;
    if (rider == null || !rider.isApproved || !rider.usesApp) {
      throw const RiderException(RiderFailure.notApproved);
    }
  }

  @override
  Future<Rider?> myProfile() async => profile;

  @override
  Future<Rider> apply(RiderApplication application) async {
    if (profile != null) {
      throw const RiderException(RiderFailure.alreadyRegistered);
    }
    final digits = PaymentPhone.normalize(application.phone);
    if (application.fullName.trim().length < 2 ||
        !PaymentPhone.isCameroonNumber(digits) ||
        application.plateNumber.trim().isEmpty ||
        application.idNumber.trim().isEmpty) {
      throw const RiderException(RiderFailure.invalid);
    }
    profile = Rider(
      id: 'rider-self-${_sequence++}',
      userId: 'mock-account',
      name: application.fullName.trim(),
      bikePlate: application.plateNumber.trim().toUpperCase(),
      phone: '+237$digits',
      city: application.city,
      vehicleType: application.vehicleType,
      idNumber: application.idNumber.trim(),
      usesApp: application.usesApp,
      approvalStatus: RiderApproval.pending,
      isOnline: false,
      distributorId: application.distributorId,
    );
    return profile!;
  }

  @override
  Future<List<Order>> jobs() async {
    _requireApproved();
    final id = profile!.id;
    return [
      for (final order in _orders)
        if (order.status.isActive &&
            (order.riderId == id || order.rider?.id == id))
          order,
    ];
  }

  @override
  Future<Order> advance(Order order) async {
    _requireApproved();
    Order next;
    switch (order.status) {
      case OrderStatus.pending:
        next = order.copyWith(
          status: OrderStatus.confirmed,
          rawStatus: OrderStatus.confirmed.id,
        );
      case OrderStatus.confirmed:
        next = order.copyWith(
          status: OrderStatus.pickedUp,
          rawStatus: 'picked_up',
        );
      case OrderStatus.pickedUp:
        next = order.copyWith(status: OrderStatus.enRoute, rawStatus: 'en_route');
      case OrderStatus.enRoute:
      case OrderStatus.arrived:
        next = order.copyWith(
          status: OrderStatus.delivered,
          rawStatus: 'delivered',
          deliveredAt: DateTime.now(),
          paymentStatus: order.paymentMethod == PaymentMethod.cashOnDelivery
              ? PaymentStatus.paid
              : order.paymentStatus,
        );
      case OrderStatus.delivered:
      case OrderStatus.cancelled:
        return order;
    }
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index >= 0) _orders[index] = next;
    return next;
  }

  @override
  Future<void> setOnline(bool isOnline) async {
    final rider = profile;
    if (rider == null) throw const RiderException(RiderFailure.notSignedIn);
    profile = rider.copyWith(
      isOnline: isOnline && rider.isApproved ? true : false,
    );
  }

  @override
  Future<void> updatePosition({
    required String riderId,
    required double latitude,
    required double longitude,
  }) async {
    final rider = profile;
    if (rider == null || rider.id != riderId) {
      throw const RiderException(RiderFailure.notApproved);
    }
    profile = rider.copyWith(latitude: latitude, longitude: longitude);
  }

  @override
  Future<DailyCod> todaySummary() async {
    final today = summary;
    if (today != null) return today;
    var cash = 0;
    var count = 0;
    for (final order in _orders) {
      if (order.status != OrderStatus.delivered) continue;
      count++;
      if (order.paymentMethod == PaymentMethod.cashOnDelivery) {
        cash += order.totalFcfa;
      }
    }
    return DailyCod(deliveries: count, cashFcfa: cash);
  }

  /// Date-agnostic like [todaySummary], so fixtures stay stable whatever day
  /// the suite runs on; the Supabase gateway uses the server's business day.
  @override
  Future<RiderCashDay> cashDay() async {
    _requireApproved();
    final riderId = profile!.id;
    final day = businessDayOf(DateTime.now());
    var due = 0;
    var orders = 0;
    for (final order in _orders) {
      if (order.status != OrderStatus.delivered) continue;
      if (order.paymentMethod != PaymentMethod.cashOnDelivery) continue;
      if ((order.riderId ?? order.rider?.id) != riderId) continue;
      due += order.totalFcfa;
      orders++;
    }
    CashHandover? handover;
    for (final row in _handovers) {
      if (row.riderId == riderId && isSameCashDay(row.day, day)) handover = row;
    }
    return RiderCashDay(
      day: day,
      cashDueFcfa: due,
      cashOrders: orders,
      handover: handover,
    );
  }

  @override
  Future<CashHandover> confirmCashHandover({
    required int amountFcfa,
    String? note,
  }) async {
    _requireApproved();
    if (amountFcfa < 0) throw const RiderException(RiderFailure.invalid);
    final riderId = profile!.id;
    final position = await cashDay();
    final day = position.day;
    final already = _handovers.any(
      (row) => row.riderId == riderId && isSameCashDay(row.day, day),
    );
    if (already) throw const RiderException(RiderFailure.rejected);
    final handover = CashHandover(
      riderId: riderId,
      day: day,
      amountFcfa: amountFcfa,
      varianceFcfa: amountFcfa - position.cashDueFcfa,
      dueFcfa: position.cashDueFcfa,
      orderCount: position.cashOrders,
      note: note?.trim() ?? '',
      confirmedAt: DateTime.now(),
    );
    _handovers.add(handover);
    return handover;
  }
}
