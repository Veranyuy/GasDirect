import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/dispatch_service.dart';
import 'package:gazdirect/data/order_feed.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/dispatch_screen.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestOrderFeed implements OrderFeed {
  final orderController = StreamController<OrderStatusEvent>.broadcast();
  final riderController = StreamController<RiderFix>.broadcast();
  final dispatchController = StreamController<IncomingOrder>.broadcast();

  @override
  Stream<OrderStatusEvent> watchOrder(String orderId) =>
      orderController.stream;

  @override
  Stream<RiderFix> watchRider(String riderId) => riderController.stream;

  @override
  Stream<IncomingOrder> incomingOrders() => dispatchController.stream;

  @override
  Future<void> dispose() async {
    await orderController.close();
    await riderController.close();
    await dispatchController.close();
  }
}

Order _order({
  String id = '33333333-3333-4333-8333-333333333302',
  OrderStatus status = OrderStatus.confirmed,
}) =>
    Order(
      id: id,
      productId: 'tradex-12-5',
      brand: 'Tradex',
      sizeKg: 12.5,
      quantity: 1,
      unitPriceFcfa: 7900,
      deliveryFeeFcfa: 800,
      zoneName: 'Molyko Zone',
      landmark: "Bong's Hostel, 2nd floor, black gate",
      latitude: 4.148,
      longitude: 9.293,
      paymentMethod: PaymentMethod.mtnMomo,
      status: status,
      createdAt: DateTime(2026, 11, 25, 10, 30),
    );

Future<void> _pump(WidgetTester tester, AppState state, Widget screen) async {
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tracking follows realtime status and rider fixes live',
      (tester) async {
    final feed = TestOrderFeed();
    final state = AppState(feed: feed);
    await state.placeOrder();
    final order = state.orders.first;

    await _pump(tester, state, TrackingScreen(order: order));

    expect(find.text('Confirmed'), findsWidgets);
    expect(find.text('Estimated arrival: 18 min'), findsWidgets);
    expect(find.text('Live updates'), findsNothing);

    // Dispatch confirms pickup in Supabase; the row arrives over Realtime.
    feed.orderController.add(
      OrderStatusEvent(
        orderId: order.id,
        status: OrderStatus.enRoute,
        rider: demoRider,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('En route'), findsWidgets);
    expect(find.text('Estimated arrival: 8 min'), findsWidgets);
    expect(state.orders.first.status, OrderStatus.enRoute);
    expect(state.orders.first.rider?.name, demoRider.name);

    // Rider GPS fix moves the marker without any manual refresh.
    feed.riderController.add(
      const RiderFix(
        riderId: 'rider-emmanuel',
        latitude: 4.1602,
        longitude: 9.2851,
        isOnline: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(state.orders.first.rider?.latitude, closeTo(4.1602, 1e-9));

    // Final step removes the order from the active list.
    feed.orderController.add(
      OrderStatusEvent(orderId: order.id, status: OrderStatus.delivered),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delivered — enjoy your gas!'), findsWidgets);
    expect(state.activeOrder, isNull);
    expect(state.orders.first.status, OrderStatus.delivered);
  });

  testWidgets('French tracking copy switches with the live status',
      (tester) async {
    final feed = TestOrderFeed();
    final state = AppState(feed: feed, language: AppLanguage.fr);
    await state.placeOrder();

    await _pump(tester, state, TrackingScreen(order: state.orders.first));

    expect(find.text('Arrivée estimée : 18 min'), findsWidgets);
    expect(find.text('Confirmée'), findsWidgets);

    feed.orderController.add(
      OrderStatusEvent(
        orderId: state.orders.first.id,
        status: OrderStatus.arrived,
        rider: demoRider,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Le livreur est à votre portail'), findsWidgets);
    expect(find.text('Arrivé à votre portail'), findsOneWidget);
  });

  test('realtime broadcast envelopes are unwrapped as the triggers sent them',
      () {
    final wrapped = broadcastPayload({
      'type': 'broadcast',
      'event': 'order_changed',
      'payload': {
        'order_id': 'order-1',
        'status': 'en_route',
        'rider': null,
      },
    });
    expect(OrderStatus.fromId(wrapped['status'] as String?), OrderStatus.enRoute);
    expect(wrapped['order_id'], 'order-1');

    final flat = broadcastPayload({'status': 'picked_up'});
    expect(OrderStatus.fromId(flat['status'] as String?), OrderStatus.pickedUp);
  });

  test('dispatch PIN 2370 unlocks; a wrong PIN is rejected', () async {
    final state = AppState(dispatch: MockDispatchGateway());
    expect(await state.unlockDispatch('1111'), isFalse);
    expect(state.dispatchError, 'invalid');
    expect(state.dispatchUnlocked, isFalse);

    expect(await state.unlockDispatch('2370'), isTrue);
    expect(state.dispatchUnlocked, isTrue);
    await state.lockDispatch();
    expect(state.dispatchUnlocked, isFalse);
  });

  testWidgets(
      'the hidden subtitle long-press gates the console, then dispatch advances orders',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final order = _order();
    final dispatch = MockDispatchGateway(orders: [order]);
    final state = AppState(dispatch: dispatch);

    await _pump(tester, state, const Scaffold(body: HomeScreen()));

    // The logo long-press belongs to the admin sign-in; ops keeps its own
    // hidden entry so customers never trip over either.
    await tester.longPress(
      find.byKey(const ValueKey('gazdirect-service-cities')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dispatch access'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('dispatch-pin')),
      '2370',
    );
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(find.byType(DispatchScreen), findsOneWidget);
    expect(find.text('Rider Dispatch'), findsOneWidget);

    final advance = find.text('Advance to Picked up');
    await tester.ensureVisible(advance);
    await tester.tap(advance);
    await tester.pumpAndSettle();

    // Advancing assigns the selected rider, so the order moves into the rider
    // workspace, which names the next step explicitly.
    expect(find.text('Start Delivery (En Route)'), findsOneWidget);
    final active = await dispatch.activeOrders();
    expect(active.single.status, OrderStatus.pickedUp);
    expect(active.single.rider?.name, demoRider.name);
  });
}
