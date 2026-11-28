import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/dispatch_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/order_feed.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/smart_pin_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/map_backdrop.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestFeed implements OrderFeed {
  final orders = StreamController<OrderStatusEvent>.broadcast();
  final riders = StreamController<RiderFix>.broadcast();
  final dispatch = StreamController<IncomingOrder>.broadcast();

  @override
  Stream<OrderStatusEvent> watchOrder(String orderId) => orders.stream;

  @override
  Stream<RiderFix> watchRider(String riderId) => riders.stream;

  @override
  Stream<IncomingOrder> incomingOrders() => dispatch.stream;

  @override
  Future<void> dispose() async {
    await orders.close();
    await riders.close();
    await dispatch.close();
  }
}

/// In-memory catalog + orders, with the ability to swap the server snapshot.
class _Repo implements GasRepository {
  _Repo({List<Order> orders = const []}) : _orders = List.of(orders);

  List<Order> _orders;

  void setOrders(List<Order> next) => _orders = List.of(next);

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<Order>> fetchOrders() async => List.of(_orders);

  @override
  Future<List<ShopItem>> fetchShopItems() async => demoShopItems;

  @override
  Future<Order> createOrder(Order draft) async {
    _orders = [draft, ..._orders];
    return draft;
  }

  @override
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async =>
      null;

  @override
  Future<void> confirmDelivery(String orderId) async {}
}

class _OfflineRepo extends _Repo {
  @override
  Future<List<Order>> fetchOrders() async =>
      throw StateError('offline');
}

Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget screen, {
  Size size = const Size(430, 1000),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      // A fresh key drops the previous Navigator route stack between pumps.
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pushes the pin screen on top of a placeholder so confirming can pop back.
Future<void> _openPin(WidgetTester tester, AppState state) async {
  await tester.binding.setSurfaceSize(const Size(430, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SmartPinScreen(),
                  ),
                ),
                child: const Text('open pin'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open pin'));
  await tester.pumpAndSettle();
}

Future<void> _tapMap(WidgetTester tester, double fx, double fy) async {
  final map = tester.getRect(find.byType(MapBackdrop));
  await tester.tapAt(
    Offset(map.left + map.width * fx, map.top + map.height * fy),
  );
  await tester.pumpAndSettle();
}

Future<void> _orderNow(WidgetTester tester) async {
  // Cash checkout requires a contact number; wallets use their own field.
  final contact = find.byKey(const ValueKey('contact-phone'));
  if (contact.evaluate().isNotEmpty) {
    await tester.enterText(contact, '677123456');
    await tester.pump();
  }
  await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'Molyko pin, fee and landmark reach checkout, the order, tracking and Orders',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await _openPin(tester, state);

    expect(find.byType(SmartPinScreen), findsOneWidget);
    expect(find.text('Molyko, Buea'), findsWidgets);

    // Molyko is the default pin: no warning, fee shown with the zone.
    expect(
      find.text(
        'GazDirect currently delivers only in Buea & Limbe — expanding soon!',
      ),
      findsNothing,
    );
    expect(find.text('800 FCFA'), findsOneWidget);

    // The map is framed on the Buea zones; this point is closest to Molyko.
    await _tapMap(tester, 0.81, 0.53);
    await tester.enterText(find.byType(TextField), 'Blue gate, Molyko');
    await tester.tap(find.text('Confirm Location'));
    await tester.pumpAndSettle();

    expect(find.byType(SmartPinScreen), findsNothing);
    expect(state.landmark, 'Blue gate, Molyko');
    expect(state.zoneName, 'Molyko, Buea');
    expect(state.latitude, closeTo(4.148, 0.002));
    expect(state.longitude, closeTo(9.293, 0.002));
    expect(state.selectedZone.feeFcfa, 800);

    // Checkout prices the pinned zone and carries the landmark.
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);
    await _pump(tester, state, const CheckoutScreen());
    expect(find.text('Molyko Zone'), findsOneWidget);
    expect(find.text('800 FCFA'), findsOneWidget);

    await _orderNow(tester);

    final order = state.orders.first;
    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(order.zoneName, 'Molyko Zone');
    expect(order.landmark, 'Blue gate, Molyko');
    expect(order.latitude, closeTo(4.148, 0.002));
    expect(order.longitude, closeTo(9.293, 0.002));
    expect(order.deliveryFeeFcfa, 800);
    expect(order.totalFcfa, 8700);
    expect(find.text('Blue gate, Molyko'), findsOneWidget);

    // The Orders tab keeps the same zone, fee and landmark.
    await _pump(tester, state, const Scaffold(body: OrdersScreen()));
    expect(find.text('Molyko Zone'), findsWidgets);
    expect(find.text('Blue gate, Molyko'), findsOneWidget);
    expect(find.text('800 FCFA'), findsWidgets);
  });

  testWidgets('a Limbe pin prices the Limbe zone and stays French end to end',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(language: AppLanguage.fr);
    await state.setCity('Limbe');
    await _openPin(tester, state);

    // The saved Buea pin is re-seeded on the closest Limbe neighbourhood.
    expect(find.text('Mile 4, Limbe'), findsWidgets);
    expect(find.text('2,500 FCFA'), findsOneWidget);
    expect(find.text('Hors zone desservie'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Pharmacie Down Beach');
    await tester.tap(find.text('Confirmer la position'));
    await tester.pumpAndSettle();

    expect(state.zoneName, 'Mile 4, Limbe');
    expect(state.selectedZone.id, 'limbe-mile-4');
    expect(state.selectedZone.feeFcfa, 2500);
    expect(state.latitude, lessThan(4.07));

    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);
    await _pump(tester, state, const CheckoutScreen());
    expect(find.text('Récapitulatif'), findsOneWidget);
    expect(find.text('Frais de livraison :'), findsOneWidget);
    expect(find.text('Mile 4 Zone'), findsOneWidget);
    expect(find.text('2,500 FCFA'), findsOneWidget);

    await _orderNow(tester);

    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(find.text('Livraison en cours'), findsOneWidget);
    expect(find.text('Pharmacie Down Beach'), findsOneWidget);
    expect(find.text('Paiement à la livraison'), findsWidgets);

    final order = state.orders.first;
    expect(order.zoneName, 'Mile 4 Zone');
    expect(order.deliveryFeeFcfa, 2500);
    expect(order.landmark, 'Pharmacie Down Beach');
  });

  testWidgets('dispatch walks every step and rider GPS animates tracking in EN/FR',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final feed = _TestFeed();
    final state = AppState(
      feed: feed,
      dispatch: MockDispatchGateway(),
    );
    await state.placeOrder();
    expect(await state.unlockDispatch('2370'), isTrue);

    await _pump(tester, state, TrackingScreen(order: state.orders.first));
    expect(find.text('Confirmed'), findsWidgets);
    expect(find.text('Estimated arrival: 18 min'), findsWidgets);

    var order = state.orders.first;

    // confirming -> picked_up
    order = await state.dispatchAdvance(order);
    feed.orders.add(
      OrderStatusEvent(
        orderId: order.id,
        status: OrderStatus.pickedUp,
        rider: order.rider,
      ),
    );
    await tester.pumpAndSettle();
    expect(state.orderById(order.id)?.status, OrderStatus.pickedUp);
    expect(find.text('Rider Picked Up!'), findsWidgets);
    expect(find.text('Emmanuel N.'), findsOneWidget);

    // Rider GPS fix moves the marker without a refresh.
    final before = tester
        .widget<AnimatedAlign>(find.byType(AnimatedAlign))
        .alignment;
    feed.riders.add(
      const RiderFix(
        riderId: 'rider-emmanuel',
        latitude: 4.1555,
        longitude: 9.2885,
        isOnline: true,
      ),
    );
    await tester.pumpAndSettle();
    final after =
        tester.widget<AnimatedAlign>(find.byType(AnimatedAlign)).alignment;
    expect(after, isNot(before));
    expect(state.orders.first.rider?.latitude, closeTo(4.1555, 1e-9));

    // picked_up -> en_route -> arrived
    for (final next in [OrderStatus.enRoute, OrderStatus.arrived]) {
      order = await state.dispatchAdvance(state.orderById(order.id)!);
      feed.orders.add(
        OrderStatusEvent(
          orderId: order.id,
          status: next,
          rider: order.rider,
        ),
      );
      await tester.pumpAndSettle();
      expect(state.orderById(order.id)?.status, next);
    }

    expect(find.text('Arrived at your gate'), findsWidgets);

    // Mid-delivery language switch keeps live state, only copy changes.
    state.setLanguage(AppLanguage.fr);
    await tester.pumpAndSettle();
    expect(find.text('Arrivé à votre portail'), findsWidgets);
    expect(find.text('Le livreur est à votre portail'), findsWidgets);
    expect(find.text('Actualiser le statut'), findsOneWidget);

    // arrived -> delivered closes the journey.
    order = await state.dispatchAdvance(state.orderById(order.id)!);
    feed.orders.add(
      OrderStatusEvent(orderId: order.id, status: OrderStatus.delivered),
    );
    await tester.pumpAndSettle();
    expect(state.orderById(order.id)?.status, OrderStatus.delivered);
    expect(state.activeOrder, isNull);
    expect(find.text('Livrée — profitez de votre gaz !'), findsWidgets);
  });

  test('a replayed realtime frame never rolls the order back; refresh recovers',
      () async {
    final repo = _Repo();
    final feed = _TestFeed();
    final state = AppState(repository: repo, feed: feed);
    await state.placeOrder();
    final order = state.orders.first;

    feed.orders.add(
      OrderStatusEvent(orderId: order.id, status: OrderStatus.enRoute),
    );
    await Future<void>.delayed(Duration.zero);

    // A late frame from before the pickup must be ignored.
    feed.orders.add(
      OrderStatusEvent(orderId: order.id, status: OrderStatus.pickedUp),
    );
    await Future<void>.delayed(Duration.zero);
    expect(state.orders.first.status, OrderStatus.enRoute);

    // A dropped frame is repaired by the manual/app-resume refetch.
    repo.setOrders([state.orders.first.copyWith(status: OrderStatus.arrived)]);
    expect(await state.refreshOrders(), isTrue);
    expect(state.orders.first.status, OrderStatus.arrived);
    expect(state.activeOrder?.status, OrderStatus.arrived);

    await feed.dispose();
    state.dispose();
  });

  test('refresh reports failure instead of pretending to be live', () async {
    final state = AppState(repository: _OfflineRepo());
    expect(await state.refreshOrders(), isFalse);
    state.dispose();
  });
}
