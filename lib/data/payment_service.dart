import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/guest_session.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';

/// One payment server response.
class PaymentResult {
  const PaymentResult({required this.orderId, required this.status});

  final String orderId;
  final PaymentStatus status;
}

class PaymentException implements Exception {
  const PaymentException(this.code);

  final String code;

  @override
  String toString() => code;
}

/// Payment boundary: the widget tree never talks to an aggregator directly.
abstract class PaymentGateway {
  /// Settlements that arrive outside the HTTP path (sandbox timers).
  Stream<PaymentResult> get settlements;

  Future<PaymentResult> initiate({
    required Order order,
    required PaymentMethod method,
    required String phone,
  });

  Future<void> dispose();
}

/// Calls the `initiate-payment` Edge Function with the guest's own header.
///
/// The function holds the aggregator secrets and writes `payment_status` with
/// the service role; the app only ever reads the resulting status.
class SupabasePaymentGateway implements PaymentGateway {
  SupabasePaymentGateway({required this.guestId, SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final String guestId;

  @override
  Stream<PaymentResult> get settlements => const Stream<PaymentResult>.empty();

  @override
  Future<PaymentResult> initiate({
    required Order order,
    required PaymentMethod method,
    required String phone,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'initiate-payment',
        body: {'order_id': order.id, 'method': method.id, 'phone': phone},
        headers: {GuestSession.headerName: guestId},
      );
      final data = response.data;
      if (data is! Map) throw const PaymentException('unexpected_response');
      return PaymentResult(
        orderId: order.id,
        status: PaymentStatus.fromId(data['payment_status'] as String?),
      );
    } on FunctionException catch (error) {
      throw PaymentException('payment_failed_${error.status}');
    }
  }

  @override
  Future<void> dispose() async {}
}

/// Release fallback when Supabase could not be reached at startup.
///
/// It never reports a settlement, so a launch without a backend can not mark
/// an order paid locally.
class OfflinePaymentGateway implements PaymentGateway {
  const OfflinePaymentGateway();

  @override
  Stream<PaymentResult> get settlements => const Stream<PaymentResult>.empty();

  @override
  Future<PaymentResult> initiate({
    required Order order,
    required PaymentMethod method,
    required String phone,
  }) async {
    throw const PaymentException('offline');
  }

  @override
  Future<void> dispose() async {}
}

/// In-memory payment server used by tests and the offline demo.
///
/// Mirrors the sandbox Edge Function: the request returns `processing` and a
/// settlement lands a moment later. Numbers ending in 0000 are declined.
class MockPaymentGateway implements PaymentGateway {
  MockPaymentGateway({this.settleDelay = const Duration(seconds: 4)});

  final Duration settleDelay;
  final StreamController<PaymentResult> _settlements =
      StreamController<PaymentResult>.broadcast();
  Timer? _timer;

  @override
  Stream<PaymentResult> get settlements => _settlements.stream;

  @override
  Future<PaymentResult> initiate({
    required Order order,
    required PaymentMethod method,
    required String phone,
  }) async {
    _timer?.cancel();
    _timer = Timer(settleDelay, () {
      if (_settlements.isClosed) return;
      _settlements.add(
        PaymentResult(
          orderId: order.id,
          status: phone.endsWith('0000')
              ? PaymentStatus.failed
              : PaymentStatus.paid,
        ),
      );
    });
    return PaymentResult(orderId: order.id, status: PaymentStatus.processing);
  }

  @override
  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    await _settlements.close();
  }
}
