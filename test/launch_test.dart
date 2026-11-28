import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server that answers with a real catalogue so the cache has something to
/// persist; it is intentionally not wired to demo mode.
class _SnapshotRepo implements GasRepository {
  _SnapshotRepo(this.orders);

  final List<Order> orders;

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<ShopItem>> fetchShopItems() async => demoShopItems;

  @override
  Future<List<Order>> fetchOrders() async => orders;

  @override
  Future<Order> createOrder(Order draft) async => draft;

  @override
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async =>
      null;

  @override
  Future<void> confirmDelivery(String orderId) async {}
}

Order _cachedOrder() => Order(
      id: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
      productId: 'tradex-12-5',
      brand: 'Tradex',
      sizeKg: 12.5,
      quantity: 1,
      unitPriceFcfa: 7900,
      deliveryFeeFcfa: 800,
      zoneName: 'Molyko Zone',
      landmark: 'Blue gate',
      latitude: 4.148,
      longitude: 9.293,
      paymentMethod: PaymentMethod.cashOnDelivery,
      status: OrderStatus.confirmed,
      createdAt: DateTime(2026, 11, 27, 9),
    );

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
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('cash-only launch defaults to cash and ignores wallet choices', () {
    final state = AppState(demoMode: true);

    expect(state.mobileMoneyEnabled, isFalse);
    expect(state.paymentMethod, PaymentMethod.cashOnDelivery);

    state.selectPaymentMethod(PaymentMethod.mtnMomo);
    expect(state.paymentMethod, PaymentMethod.cashOnDelivery);
  });

  test('mobile money stays intact behind the build flag', () {
    final state = AppState(demoMode: true, mobileMoneyEnabled: true);

    expect(state.paymentMethod, PaymentMethod.mtnMomo);
    state.selectPaymentMethod(PaymentMethod.orangeMoney);
    expect(state.paymentMethod, PaymentMethod.orangeMoney);
  });

  test('a cash-only order is placed without a wallet number', () async {
    final state = AppState(demoMode: true);
    final order = await state.placeOrder();

    expect(order.paymentMethod, PaymentMethod.cashOnDelivery);
    expect(order.customerPhone, isEmpty);
    expect(state.paymentPhone, isEmpty);
  });

  testWidgets('checkout marks wallets as coming soon, not selectable',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const CheckoutScreen());

    expect(find.text('Cash on Delivery'), findsOneWidget);
    expect(find.text('MTN MoMo & Orange Money'), findsOneWidget);
    expect(
      find.text('Coming soon — pay cash on delivery for now.'),
      findsOneWidget,
    );
    expect(find.text('MTN MoMo'), findsNothing);
    expect(find.text('Orange Money'), findsNothing);
    expect(find.byKey(const ValueKey('payment-phone')), findsNothing);
  });

  testWidgets('the same checkout asks for a wallet number when enabled',
      (tester) async {
    final state = AppState(demoMode: true, mobileMoneyEnabled: true);
    await _pump(tester, state, const CheckoutScreen());

    expect(find.text('MTN MoMo'), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-phone')), findsOneWidget);
    expect(find.text('MTN MoMo & Orange Money'), findsNothing);
  });

  testWidgets('release never seeds demo prices or fake orders', (tester) async {
    final state = AppState(
      demoMode: false,
      repository: const UnavailableGasRepository(),
    );
    await state.load();

    expect(state.isOffline, isTrue);
    expect(state.hasCatalogue, isFalse);
    expect(state.products, isEmpty);
    expect(state.zones, isEmpty);
    expect(state.shopItems, isEmpty);
    expect(state.orders, isEmpty);

    await _pump(
      tester,
      state,
      const Scaffold(body: HomeScreen()),
      size: const Size(390, 844),
    );

    expect(find.text('Catalogue unavailable'), findsOneWidget);
    expect(find.text('Running low?'), findsNothing);
    expect(find.textContaining('GD-2418'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);

    state.setLanguage(AppLanguage.fr);
    await tester.pumpAndSettle();
    expect(find.text('Catalogue indisponible'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.textContaining('Bientôt à court'), findsNothing);
  });

  test('release restores the last good snapshot when offline', () async {
    final online = AppState(
      demoMode: false,
      repository: _SnapshotRepo([_cachedOrder()]),
    );
    await online.load();
    expect(online.orders, hasLength(1));

    final offline = AppState(
      demoMode: false,
      repository: const UnavailableGasRepository(),
    );
    await offline.load();

    expect(offline.isOffline, isTrue);
    expect(offline.products, isNotEmpty);
    expect(offline.products.first.brand, 'Tradex');
    expect(offline.orders.single.id, 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee');
    expect(offline.orders.single.paymentMethod, PaymentMethod.cashOnDelivery);
  });

  test('debug mode keeps the fixtures for local work and tests', () async {
    final state = AppState(demoMode: true);
    await state.load();

    expect(state.products, isNotEmpty);
    expect(state.orders, hasLength(demoOrders.length));
  });
}
