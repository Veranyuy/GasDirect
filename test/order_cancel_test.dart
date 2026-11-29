import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serves one order and records cancellations; can refuse like the database.
class _CancelRepo extends MockGasRepository {
  _CancelRepo({this.orders = const [], this.refusal});

  final List<Order> orders;
  final Object? refusal;
  final List<String> cancelled = [];

  @override
  Future<List<Order>> fetchOrders() async => List.of(orders);

  @override
  Future<void> cancelOrder(String orderId) async {
    final problem = refusal;
    if (problem != null) throw problem;
    cancelled.add(orderId);
  }
}

Order _order({
  String id = 'GD-9001',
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
      paymentMethod: PaymentMethod.cashOnDelivery,
      status: status,
      city: 'Buea',
      createdAt: DateTime(2026, 11, 29, 9),
    );

Future<AppState> _state(_CancelRepo repo) async {
  final state = AppState(demoMode: true, repository: repo);
  await state.refreshOrders();
  return state;
}

Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget screen, {
  Size size = const Size(390, 900),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: Scaffold(body: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a confirming order can be cancelled from Orders',
      (tester) async {
    final repo = _CancelRepo(orders: [_order()]);
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    final cancel = find.byKey(const ValueKey('orders-cancel-GD-9001'));
    expect(cancel, findsOneWidget);

    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cancel-order-dialog')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cancel-order-confirm')));
    await tester.pumpAndSettle();

    expect(repo.cancelled, ['GD-9001']);
    expect(state.orders.single.status, OrderStatus.cancelled);
    expect(find.text('Order cancelled.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('orders-cancel-GD-9001')),
      findsNothing,
    );
  });

  testWidgets('keeping the order leaves it untouched', (tester) async {
    final repo = _CancelRepo(orders: [_order()]);
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    await tester.tap(find.byKey(const ValueKey('orders-cancel-GD-9001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cancel-order-keep')));
    await tester.pumpAndSettle();

    expect(repo.cancelled, isEmpty);
    expect(state.orders.single.status, OrderStatus.confirmed);
  });

  testWidgets('a dispatched order offers no cancel button', (tester) async {
    final repo = _CancelRepo(orders: [_order(status: OrderStatus.pickedUp)]);
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    expect(
      find.byKey(const ValueKey('orders-cancel-GD-9001')),
      findsNothing,
    );
  });

  testWidgets('the tracking screen can cancel before dispatch', (tester) async {
    final order = _order();
    final repo = _CancelRepo(orders: [order]);
    final state = await _state(repo);
    await _pump(tester, state, TrackingScreen(order: order));

    await tester.tap(find.byKey(const ValueKey('tracking-cancel-GD-9001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cancel-order-confirm')));
    await tester.pumpAndSettle();

    expect(repo.cancelled, ['GD-9001']);
    expect(state.orders.single.status, OrderStatus.cancelled);
  });

  testWidgets('a refusal from the server is explained, not swallowed',
      (tester) async {
    final repo = _CancelRepo(
      orders: [_order()],
      refusal: StateError('order already dispatched'),
    );
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    await tester.tap(find.byKey(const ValueKey('orders-cancel-GD-9001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cancel-order-confirm')));
    await tester.pumpAndSettle();

    expect(state.orders.single.status, OrderStatus.confirmed);
    expect(
      find.text(
        'The depot already started this delivery, so it can no longer be '
        'cancelled.',
      ),
      findsOneWidget,
    );
  });
}
