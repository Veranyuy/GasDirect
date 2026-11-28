import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/dispatch_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/dispatch_screen.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/shop_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Repository whose reads can be delayed past the app's own timeout.
class _Repo implements GasRepository {
  _Repo({
    this.ordersDelay,
    this.orderDelay,
    this.failOrders = false,
    this.createError,
  });

  Duration? ordersDelay;
  Duration? orderDelay;
  bool failOrders;
  Object? createError;

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<ShopItem>> fetchShopItems() async => demoShopItems;

  @override
  Future<List<Order>> fetchOrders() async {
    if (failOrders) throw StateError('offline');
    final delay = ordersDelay;
    if (delay != null) await Future<void>.delayed(delay);
    return const [];
  }

  @override
  Future<Order> createOrder(Order draft) async {
    final error = createError;
    if (error != null) throw error;
    final delay = orderDelay;
    if (delay != null) await Future<void>.delayed(delay);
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

Future<void> _pumpAt(
  WidgetTester tester,
  AppState state,
  Widget screen,
  Size size,
) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: screen,
      ),
    ),
  );
  // Explicit pumps instead of pumpAndSettle: a screen that never stops
  // animating must fail the assertions below, not hang the suite.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  // Any RenderFlex overflow surfaces here as a caught framework exception.
  expect(tester.takeException(), isNull);
}

void main() {
  test('a stalled backend resolves offline instead of hanging, then recovers',
      () async {
    final repo = _Repo(ordersDelay: const Duration(milliseconds: 300));
    final state = AppState(
      repository: repo,
      networkTimeout: const Duration(milliseconds: 20),
    );

    await state.load();

    expect(state.isLoading, isFalse);
    expect(state.isOffline, isTrue);
    // The catalogue stays usable from the saved defaults.
    expect(state.products, isNotEmpty);
    expect(state.shopItems, isNotEmpty);

    repo.ordersDelay = null;
    await state.load();

    expect(state.isOffline, isFalse);
    expect(state.isLoading, isFalse);
    expect(state.orders, isEmpty);
  });

  test('a placed order clears a stale offline banner', () async {
    final state = AppState(repository: _Repo(failOrders: true));
    await state.load();
    expect(state.isOffline, isTrue);

    await state.placeOrder();

    expect(state.isOffline, isFalse);
    expect(state.orders, hasLength(demoOrders.length + 1));
  });

  testWidgets('home warns about an offline fallback and retries in EN and FR',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = _Repo(failOrders: true);
    final state = AppState(repository: repo);
    await state.load();

    await _pumpAt(
      tester,
      state,
      const Scaffold(body: HomeScreen()),
      const Size(390, 844),
    );

    expect(find.textContaining('You’re offline'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    state.setLanguage(AppLanguage.fr);
    await tester.pump();
    expect(find.textContaining('Vous êtes hors ligne'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);

    repo.failOrders = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(state.isOffline, isFalse);
    expect(find.textContaining('hors ligne'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a slow placement times out with a visible message, not a stuck slider',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = _Repo(orderDelay: const Duration(milliseconds: 250));
    final state = AppState(
      repository: repo,
      orderTimeout: const Duration(milliseconds: 30),
    );
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);

    await _pumpAt(
      tester,
      state,
      const CheckoutScreen(),
      const Size(430, 1000),
    );

    // Cash checkout requires a contact number before the order can go out.
    await tester.enterText(
      find.byKey(const ValueKey('contact-phone')),
      '677123456',
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    // The slide control completes after 140 ms, then the 30 ms order timeout.
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();

    expect(
      find.text('Could not place the order — try again'),
      findsOneWidget,
    );
    expect(state.orders.length, demoOrders.length);
    expect(find.byType(CheckoutScreen), findsOneWidget);

    // The slide control is rebuilt and usable for another attempt.
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);

    // Let the abandoned repository timer finish.
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sold-out extra shows a stock message, not a generic failure',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(
      repository: _Repo(
        createError: Exception(
          'PostgrestException: insufficient stock for Reinforced Gas Hose Pipe',
        ),
      ),
    );
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);
    state.addShopItem(demoShopItems.first);

    await _pumpAt(
      tester,
      state,
      const CheckoutScreen(),
      const Size(430, 1000),
    );

    await tester.enterText(
      find.byKey(const ValueKey('contact-phone')),
      '677123456',
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    await tester.pump();

    expect(
      find.text('An extra just sold out — adjust your cart and try again'),
      findsOneWidget,
    );
    expect(state.orders, hasLength(demoOrders.length));
    // The cart is kept so the customer can adjust the quantity.
    expect(state.cartCount, 1);
    expect(find.byType(CheckoutScreen), findsOneWidget);
  });

  testWidgets('all customer screens fit a 360x740 phone in EN and FR',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);
    const phone = Size(360, 740);

    await _pumpAt(
      tester,
      state,
      const Scaffold(body: HomeScreen()),
      phone,
    );
    await _pumpAt(tester, state, const ShopScreen(), phone);
    await _pumpAt(tester, state, const CheckoutScreen(), phone);

    state.addShopItem(demoShopItems.first);
    state.addShopItem(demoShopItems[3]);
    await _pumpAt(tester, state, const CheckoutScreen(), phone);

    state.setLanguage(AppLanguage.fr);
    await _pumpAt(
      tester,
      state,
      const Scaffold(body: HomeScreen()),
      phone,
    );
    await _pumpAt(tester, state, const ShopScreen(), phone);
    await _pumpAt(tester, state, const CheckoutScreen(), phone);

    state.setAccessoriesOnly(true);
    await _pumpAt(tester, state, const CheckoutScreen(), phone);

    state.setAccessoriesOnly(false);
    await state.placeOrder();
    final order = state.orders.first;
    expect(order.accessories.length, 2);

    await _pumpAt(
      tester,
      state,
      const Scaffold(body: OrdersScreen()),
      phone,
    );
    await _pumpAt(tester, state, TrackingScreen(order: order), phone);

    final dispatchState = AppState(
      dispatch: MockDispatchGateway(orders: [order]),
      language: AppLanguage.fr,
    );
    await dispatchState.unlockDispatch('2370');
    await _pumpAt(tester, dispatchState, const DispatchScreen(), phone);
  });

  test('dispatch keeps the accessory snapshot and FR labels after an advance',
      () async {
    final state = AppState(dispatch: MockDispatchGateway());
    state.addShopItem(demoShopItems.first);
    await state.placeOrder();
    expect(await state.unlockDispatch('2370'), isTrue);

    var order = state.orders.first;
    expect(order.accessories.single.nameEn, 'Reinforced Gas Hose Pipe');
    expect(order.totalFcfa, 10200);

    order = await state.dispatchAdvance(order);

    expect(order.status, OrderStatus.pickedUp);
    expect(order.accessories.single.quantity, 1);
    expect(order.accessoriesTotalFcfa, 1500);
    expect(order.totalFcfa, 10200);

    state.setLanguage(AppLanguage.fr);
    expect(state.t.accessoryName(order.accessories.single), 'Tuyau de gaz renforcé');
    expect(state.t.stepLabel(order.status), 'Récupérée');
  });
}
