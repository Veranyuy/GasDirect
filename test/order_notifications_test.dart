import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/order_feed.dart';
import 'package:gazdirect/data/rider_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/order_alert.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/main_shell.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _orderId = '11111111-2222-3333-4444-555555555555';
const String _orderCode = 'GD-111111';

/// Drives each realtime stream by hand and records which inbox topics an
/// [AppState] subscribed to.
class _AlertFeed implements OrderFeed {
  final orderEvents = StreamController<OrderStatusEvent>.broadcast();
  final depotEvents = StreamController<OrderAlertEvent>.broadcast();
  final riderEvents = StreamController<OrderAlertEvent>.broadcast();
  String? depotId;
  String? riderId;

  @override
  Stream<OrderStatusEvent> watchOrder(String orderId) => orderEvents.stream;

  @override
  Stream<RiderFix> watchRider(String riderId) => const Stream.empty();

  @override
  Stream<OrderAlertEvent> watchDepot(String distributorId) {
    depotId = distributorId;
    return depotEvents.stream;
  }

  @override
  Stream<OrderAlertEvent> watchRiderOrders(String id) {
    riderId = id;
    return riderEvents.stream;
  }

  @override
  Stream<IncomingOrder> incomingOrders() => const Stream.empty();

  @override
  Future<void> dispose() async {}
}

class _Orders extends MockGasRepository {
  _Orders(this.order);

  final Order order;

  @override
  Future<List<Order>> fetchOrders() async => [order];
}

class _Auth extends AuthGateway {
  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async => AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async => AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<void> signOut() async {}
}

Order _activeOrder() => Order(
  id: _orderId,
  productId: 'tradex-12-5',
  brand: 'Tradex',
  sizeKg: 12.5,
  quantity: 1,
  unitPriceFcfa: 7900,
  deliveryFeeFcfa: 800,
  zoneName: 'Molyko Zone',
  landmark: "Bong's Hostel",
  latitude: 4.148,
  longitude: 9.293,
  paymentMethod: PaymentMethod.cashOnDelivery,
  status: OrderStatus.confirmed,
  city: 'Buea',
  distributorId: 'dep-buea',
  createdAt: DateTime(2026, 11, 30, 9),
);

Future<AppState> _customerState(_AlertFeed feed) async {
  final state = AppState(
    demoMode: true,
    feed: feed,
    repository: _Orders(_activeOrder()),
  );
  await state.refreshOrders();
  return state;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a status change alerts the customer once', () async {
    final feed = _AlertFeed();
    final state = await _customerState(feed);
    addTearDown(state.dispose);
    final alerts = <OrderAlert>[];
    final sub = state.orderAlerts.listen(alerts.add);
    addTearDown(sub.cancel);

    feed.orderEvents.add(
      const OrderStatusEvent(orderId: _orderId, status: OrderStatus.enRoute),
    );
    await pumpEventQueue();

    expect(alerts, hasLength(1));
    expect(alerts.single.audience, OrderAudience.customer);
    expect(alerts.single.kind, OrderAlertKind.onTheWay);
    expect(alerts.single.code, _orderCode);

    // A replayed frame for a change already announced is dropped.
    feed.orderEvents.add(
      const OrderStatusEvent(orderId: _orderId, status: OrderStatus.enRoute),
    );
    await pumpEventQueue();
    expect(alerts, hasLength(1));

    feed.orderEvents.add(
      const OrderStatusEvent(orderId: _orderId, status: OrderStatus.delivered),
    );
    await pumpEventQueue();
    expect(alerts.last.kind, OrderAlertKind.delivered);
  });

  test('a depot hears about a new order and a cancellation only', () async {
    final feed = _AlertFeed();
    final state = AppState(demoMode: true, feed: feed, auth: _Auth());
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'owner@example.com',
      password: 'secret123',
    );
    await pumpEventQueue();
    expect(feed.depotId, 'dep-buea');

    final alerts = <OrderAlert>[];
    final sub = state.orderAlerts.listen(alerts.add);
    addTearDown(sub.cancel);

    feed.depotEvents.add(
      const OrderAlertEvent(
        orderId: _orderId,
        status: OrderStatus.confirmed,
        isNew: true,
      ),
    );
    await pumpEventQueue();
    expect(alerts.single.kind, OrderAlertKind.placed);
    expect(alerts.single.audience, OrderAudience.depot);

    // The depot's own progress steps reload the list without alerting.
    feed.depotEvents.add(
      const OrderAlertEvent(orderId: _orderId, status: OrderStatus.enRoute),
    );
    await pumpEventQueue();
    expect(alerts, hasLength(1));

    feed.depotEvents.add(
      const OrderAlertEvent(orderId: _orderId, status: OrderStatus.cancelled),
    );
    await pumpEventQueue();
    expect(alerts.last.kind, OrderAlertKind.cancelled);
  });

  test('a rider hears about an assignment and a cancellation only', () async {
    const rider = Rider(
      id: 'rider-emmanuel',
      name: 'Emmanuel N.',
      bikePlate: 'SW 451 BH',
      phone: '+237677000111',
      approvalStatus: RiderApproval.approved,
      usesApp: true,
    );
    final feed = _AlertFeed();
    final state = AppState(
      demoMode: true,
      feed: feed,
      auth: _Auth(),
      riders: MockRiderGateway(profile: rider),
    );
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'rider@example.com',
      password: 'secret123',
    );
    await pumpEventQueue();
    expect(feed.riderId, 'rider-emmanuel');

    final alerts = <OrderAlert>[];
    final sub = state.orderAlerts.listen(alerts.add);
    addTearDown(sub.cancel);

    feed.riderEvents.add(
      const OrderAlertEvent(
        orderId: _orderId,
        status: OrderStatus.confirmed,
        riderAssigned: true,
      ),
    );
    await pumpEventQueue();
    expect(alerts.single.kind, OrderAlertKind.assigned);
    expect(alerts.single.audience, OrderAudience.rider);

    feed.riderEvents.add(
      const OrderAlertEvent(orderId: _orderId, status: OrderStatus.enRoute),
    );
    await pumpEventQueue();
    expect(alerts, hasLength(1));

    feed.riderEvents.add(
      const OrderAlertEvent(orderId: _orderId, status: OrderStatus.cancelled),
    );
    await pumpEventQueue();
    expect(alerts.last.kind, OrderAlertKind.cancelled);
  });

  testWidgets('the shell shows the customer alert with a way to the order', (
    tester,
  ) async {
    final feed = _AlertFeed();
    final state = await _customerState(feed);
    addTearDown(state.dispose);
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      GazScope(
        state: state,
        child: MaterialApp(theme: AppTheme.light(), home: const MainShell()),
      ),
    );
    await tester.pumpAndSettle();

    feed.orderEvents.add(
      const OrderStatusEvent(orderId: _orderId, status: OrderStatus.enRoute),
    );
    await tester.pumpAndSettle();

    expect(find.text('Order $_orderCode is on the way.'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
  });

  test('the alert copy follows the language', () {
    final alert = OrderAlert(
      orderId: _orderId,
      code: _orderCode,
      audience: OrderAudience.customer,
      kind: OrderAlertKind.onTheWay,
      at: DateTime(2026, 11, 30),
    );

    expect(
      GazStrings(AppLanguage.fr).orderAlertText(alert),
      'Commande $_orderCode en route.',
    );
    expect(
      GazStrings(AppLanguage.en).orderAlertText(alert),
      'Order $_orderCode is on the way.',
    );
  });
}
