import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/admin_config.dart';
import 'package:gazdirect/data/admin_service.dart';
import 'package:gazdirect/data/dispatch_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/admin/admin_orders_tab.dart';
import 'package:gazdirect/screens/dispatch_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/map_backdrop.dart';

/// Smartphone rider: uses the app and shares live GPS.
const Rider appRider = Rider(
  id: 'rider-app',
  name: 'Emmanuel N.',
  bikePlate: 'SW 451 BH',
  phone: '+237677451821',
  city: 'Buea',
);

/// Limbe rider on the app; shares a city with [phoneRider].
const Rider limbeAppRider = Rider(
  id: 'rider-limbe-app',
  name: 'Grace M.',
  bikePlate: 'SW 310 LT',
  phone: '+237655778899',
  city: 'Limbe',
);

/// Non-smartphone rider: dispatched by phone, no live GPS.
const Rider phoneRider = Rider(
  id: 'rider-phone',
  name: 'Paul T.',
  bikePlate: 'SW 882 CD',
  phone: '+237699112233',
  city: 'Limbe',
  usesApp: false,
);

Order _order({
  String id = '11111111-1111-4111-8111-111111111111',
  OrderStatus status = OrderStatus.confirmed,
  Rider? rider,
  bool isTracked = true,
  PaymentMethod paymentMethod = PaymentMethod.cashOnDelivery,
  PaymentStatus paymentStatus = PaymentStatus.pending,
  String city = 'Buea',
}) =>
    Order(
      id: id,
      productId: 'tradex-12-5',
      brand: 'Tradex',
      sizeKg: 12.5,
      quantity: 1,
      unitPriceFcfa: 7900,
      deliveryFeeFcfa: 800,
      zoneName: city == 'Limbe' ? 'Mile 4 Zone' : 'Molyko Zone',
      landmark: "Bong's Hostel, 2nd floor, black gate",
      latitude: 4.148,
      longitude: 9.293,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      status: status,
      customerPhone: '677123456',
      city: city,
      riderId: rider?.id,
      rider: rider,
      isTracked: isTracked,
      createdAt: DateTime(2026, 11, 27, 10, 30),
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
  test('a smartphone rider walks a tracked delivery to delivered', () async {
    final order = _order();
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: appRider,
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    var current = await state.dispatchAssignRider(order, appRider);
    expect(current.isTracked, isTrue);
    expect(current.rider?.usesApp, isTrue);

    current = await state.dispatchAdvance(current);
    expect(current.status, OrderStatus.pickedUp);

    current = await state.dispatchAdvance(current);
    expect(current.status, OrderStatus.enRoute);

    final done = await state.dispatchCompleteDelivery(current);
    expect(done.status, OrderStatus.delivered);
    expect(done.isTracked, isTrue);
    expect(await state.dispatchActiveOrders(), isEmpty);
  });

  test('a phone-call rider dispatch turns tracking off and reaches en_route',
      () async {
    final order = _order();

    // Dispatch console path.
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: phoneRider,
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    final assigned = await state.dispatchAssignRider(order, phoneRider);
    expect(assigned.isTracked, isFalse);
    expect(assigned.rider?.phone, phoneRider.phone);

    // Admin Panel path: assign, then walk up to "order sent" one step at a
    // time because the database guard accepts a single status step.
    final admin = MockAdminGateway(orders: [order]);
    await admin.signIn(email: kSuperAdminEmail, password: 'admin1234');

    var updated = await admin.assignRider(
      order,
      phoneRider,
      isTracked: phoneRider.usesApp,
    );
    expect(updated.isTracked, isFalse);
    updated = await admin.advanceOrder(updated);
    expect(updated.status, OrderStatus.pickedUp);
    updated = await admin.advanceOrder(updated);
    expect(updated.status, OrderStatus.enRoute);
    expect(updated.rider?.phone, phoneRider.phone);
  });

  test('completing a cash delivery records the cash as collected', () async {
    final order = _order(status: OrderStatus.enRoute, rider: appRider);
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: appRider,
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    final done = await state.dispatchCompleteDelivery(order);
    expect(done.status, OrderStatus.delivered);
    expect(done.paymentStatus, PaymentStatus.paid);
  });

  test('a wallet delivery is not settled by the rider', () async {
    final order = _order(
      status: OrderStatus.enRoute,
      rider: appRider,
      paymentMethod: PaymentMethod.mtnMomo,
      paymentStatus: PaymentStatus.processing,
    );
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: appRider,
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    final done = await state.dispatchCompleteDelivery(order);
    expect(done.status, OrderStatus.delivered);
    expect(done.paymentStatus, PaymentStatus.processing);
  });

  test('a tracked cash order stays Pay on Delivery until it is delivered',
      () async {
    final order = _order(status: OrderStatus.pickedUp, rider: appRider);
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: appRider,
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    final moving = await state.dispatchAdvance(order);
    expect(moving.status, OrderStatus.enRoute);
    expect(moving.paymentStatus, PaymentStatus.pending);
  });

  test('the customer closing a phone delivery settles the cash', () async {
    final state = AppState();
    final order = _order(
      status: OrderStatus.enRoute,
      rider: phoneRider,
      isTracked: false,
    );

    expect(await state.confirmOrderDelivered(order), isTrue);
    expect(state.orderById(order.id)?.status, OrderStatus.delivered);
    expect(state.orderById(order.id)?.paymentStatus, PaymentStatus.paid);
  });

  test('the customer closes a phone-call delivery once it is on the way',
      () async {
    final state = AppState();
    final order = _order(
      status: OrderStatus.enRoute,
      rider: phoneRider,
      isTracked: false,
    );

    expect(await state.confirmOrderDelivered(order), isTrue);
    expect(state.orderById(order.id)?.status, OrderStatus.delivered);
    expect(state.activeOrder, isNull);
  });

  testWidgets('French tracking replaces the map with the phone-call card',
      (tester) async {
    final state = AppState(language: AppLanguage.fr);
    final order = _order(
      status: OrderStatus.enRoute,
      rider: phoneRider,
      isTracked: false,
    );

    await _pump(tester, state, TrackingScreen(order: order));

    expect(find.byType(MapBackdrop), findsNothing);
    expect(find.text('Commande envoyée · Livreur en route'), findsOneWidget);
    expect(find.text('Paul T. · SW 882 CD'), findsOneWidget);
    expect(find.text('Appeler le livreur'), findsWidgets);
    expect(find.text('Confirmer la réception du gaz'), findsOneWidget);
    expect(
      find.text('Votre livreur vous appellera à son arrivée à votre repère.'),
      findsWidgets,
    );

    final confirm = find.byKey(const ValueKey('confirm-received'));
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(
      find.text('Livraison confirmée — profitez de votre gaz !'),
      findsWidgets,
    );
  });

  testWidgets('English tracking shows the phone-call card for an untracked order',
      (tester) async {
    final state = AppState();
    final order = _order(
      status: OrderStatus.enRoute,
      rider: phoneRider,
      isTracked: false,
    );

    await _pump(tester, state, TrackingScreen(order: order));

    expect(find.text('Order Sent · Rider On the Way'), findsOneWidget);
    expect(find.text('Call Rider'), findsWidgets);
    expect(find.text('Confirm I Received My Gas'), findsOneWidget);
    expect(
      find.text('Your rider will call you upon arrival at your landmark.'),
      findsWidgets,
    );
  });

  testWidgets('a tracked delivery still shows the live map', (tester) async {
    final state = AppState();
    final order = _order(status: OrderStatus.enRoute, rider: appRider);

    await _pump(tester, state, TrackingScreen(order: order));

    expect(find.byType(MapBackdrop), findsOneWidget);
    expect(find.text('Order Sent · Rider On the Way'), findsNothing);
  });

  testWidgets('rider mode lists my delivery with the next big action',
      (tester) async {
    final order = _order(status: OrderStatus.pickedUp, rider: appRider);
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: appRider,
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    await _pump(tester, state, const DispatchScreen());

    expect(find.text('My deliveries'), findsOneWidget);
    expect(find.text('Start Delivery (En Route)'), findsOneWidget);
    expect(find.text('Call Customer'), findsOneWidget);
  });

  test('only riders based in the order city are eligible', () {
    final roster = [appRider, phoneRider, limbeAppRider];

    expect(ridersForCity(roster, 'Buea'), [appRider]);
    expect(ridersForCity(roster, 'Limbe'), [phoneRider, limbeAppRider]);
    expect(ridersForCity(roster, ' limbe '), [phoneRider, limbeAppRider]);
    // Rows saved before riders had a city keep the whole roster available.
    expect(ridersForCity(roster, ''), roster);
  });

  testWidgets('dispatch offers a Limbe order only to Limbe riders',
      (tester) async {
    final order = _order(id: 'limbe-order', city: 'Limbe');
    final dispatch = MockDispatchGateway(
      orders: [order],
      initialRider: appRider,
      riders: [appRider, phoneRider, limbeAppRider],
    );
    final state = AppState(dispatch: dispatch);
    expect(await state.unlockDispatch('2370'), isTrue);

    await _pump(tester, state, const DispatchScreen());

    final assign = find.byKey(const ValueKey('dispatch-assign-limbe-order'));
    await tester.ensureVisible(assign);
    await tester.pumpAndSettle();
    await tester.tap(assign);
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsNWidgets(2));
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('Grace M.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('Paul T.')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Emmanuel N.'),
      ),
      findsNothing,
    );
  });

  testWidgets('the admin picker offers a Limbe order only to Limbe riders',
      (tester) async {
    final order = _order(id: 'admin-limbe-order', city: 'Limbe');
    final admin = MockAdminGateway(orders: [order]);
    await admin.signIn(email: kSuperAdminEmail, password: 'admin1234');
    await admin.saveRider(
      name: 'Grace M.',
      phone: '+237655778899',
      plate: 'SW 310 LT',
      city: 'Limbe',
      isOnline: true,
    );
    await admin.saveRider(
      name: 'Paul T.',
      phone: '+237699112233',
      plate: 'SW 882 CD',
      city: 'Limbe',
      isOnline: true,
    );
    final state = AppState(admin: admin);

    await _pump(
      tester,
      state,
      const Scaffold(body: AdminOrdersTab()),
    );

    final assign = find.byKey(const ValueKey('admin-assign-admin-limbe-order'));
    await tester.ensureVisible(assign);
    await tester.pumpAndSettle();
    await tester.tap(assign);
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsNWidgets(2));
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('Grace M.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('Paul T.')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Emmanuel N.'),
      ),
      findsNothing,
    );
  });
}
