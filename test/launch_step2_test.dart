import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/dispatch_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/order_mapper.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/dispatch_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _recoveredId = 'abc12345-0000-4000-8000-000000000000';

Order _recoveredOrder() => Order(
      id: _recoveredId,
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
      customerPhone: '671234567',
    );

Order _extrasOrder() => Order(
      id: 'def45678-0000-4000-8000-000000000000',
      productId: '',
      brand: '',
      sizeKg: 12.5,
      quantity: 0,
      unitPriceFcfa: 0,
      deliveryFeeFcfa: 800,
      zoneName: 'Molyko Zone',
      landmark: 'Blue gate',
      latitude: 4.148,
      longitude: 9.293,
      paymentMethod: PaymentMethod.cashOnDelivery,
      status: OrderStatus.confirmed,
      createdAt: DateTime(2026, 11, 27, 10),
      accessories: const [
        AccessoryLine(
          itemId: 'shop-hose-pipe',
          nameEn: 'Reinforced Gas Hose Pipe',
          nameFr: 'Tuyau de gaz renforcé',
          category: 'accessories',
          unitPriceFcfa: 1500,
          quantity: 1,
        ),
      ],
    );

class _RecoveryRepo implements GasRepository {
  _RecoveryRepo({this.order});

  final Order? order;
  String? lastCode;
  String? lastPhone;

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<ShopItem>> fetchShopItems() async => demoShopItems;

  @override
  Future<List<Order>> fetchOrders() async => const [];

  @override
  Future<Order> createOrder(Order draft) async => draft;

  @override
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async {
    lastCode = code;
    lastPhone = phone;
    return order;
  }

  @override
  Future<void> confirmDelivery(String orderId) async {}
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

  test('rider RPC and broadcast payloads never expose a phone', () {
    final rider = riderFromOrderRpc(
      {
        'rider_name': 'Emmanuel N.',
        'bike_plate': 'SW 451 BH',
        'rating': 4.8,
        'latitude': 4.152,
        'longitude': 9.296,
        'is_online': true,
      },
      'rider-1',
    );

    expect(rider.name, 'Emmanuel N.');
    expect(rider.bikePlate, 'SW 451 BH');
    expect(rider.phone, isEmpty);
    expect(rider.latitude, 4.152);
  });

  test('an accessories-only server row maps without a zero division', () {
    final order = orderFromRow({
      'id': 'def45678-0000-4000-8000-000000000000',
      'product_id': null,
      'quantity': 0,
      'subtotal_fcfa': 1500,
      'delivery_fee_fcfa': 800,
      'customer_phone': '671234567',
      'neighborhood': 'Molyko',
      'order_status': 'confirming',
      'payment_method': 'cash_on_delivery',
      'accessory_items': [
        {
          'item_id': 'shop-hose-pipe',
          'name_en': 'Reinforced Gas Hose Pipe',
          'name_fr': 'Tuyau de gaz renforcé',
          'category': 'accessories',
          'unit_price_fcfa': 1500,
          'quantity': 1,
          'total_fcfa': 1500,
        },
      ],
    });

    expect(order.hasGas, isFalse);
    expect(order.unitPriceFcfa, 1500);
    expect(order.totalFcfa, 2300);
  });

  test('recovery prepends the order returned by the server', () async {
    final repo = _RecoveryRepo(order: _recoveredOrder());
    final state = AppState(demoMode: true, repository: repo);
    final before = state.orders.length;

    final order = await state.recoverOrder(
      code: 'GD-ABC123',
      phone: '671 23 45 67',
    );

    expect(order?.id, _recoveredId);
    expect(repo.lastCode, 'GD-ABC123');
    expect(repo.lastPhone, '671 23 45 67');
    expect(state.orders, hasLength(before + 1));
    expect(state.orders.first.id, _recoveredId);
    expect(state.orderById(_recoveredId), isNotNull);
  });

  test('a mismatch leaves the order list untouched', () async {
    final repo = _RecoveryRepo();
    final state = AppState(demoMode: true, repository: repo);
    final before = state.orders.map((order) => order.id).toList();

    final order = await state.recoverOrder(
      code: 'GD-ABC123',
      phone: '671234567',
    );

    expect(order, isNull);
    expect(state.orders.map((row) => row.id), before);
  });

  testWidgets('profile shows real order stats and saves name and phone',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(
      tester,
      state,
      const Scaffold(body: ProfileScreen()),
    );

    expect(find.text('Orders placed'), findsOneWidget);
    expect(find.text('${state.ordersCount}'), findsOneWidget);
    expect(find.text(fcfa(state.ordersTotalFcfa)), findsOneWidget);
    expect(find.text('Add your name'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edit-profile')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('profile-name')),
      'Ada N.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-phone')),
      '677 12 34 56',
    );
    await tester.tap(find.byKey(const ValueKey('save-profile')));
    await tester.pumpAndSettle();

    expect(state.customerName, 'Ada N.');
    expect(state.paymentPhone, '677123456');
    expect(find.text('Ada N.'), findsOneWidget);
    expect(find.text('+237 6 77 12 34 56'), findsOneWidget);
  });

  testWidgets('cash checkout pre-fills the saved contact number',
      (tester) async {
    final state = AppState(demoMode: true);
    state.setPaymentPhone('677123456');
    await _pump(tester, state, const CheckoutScreen());

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('contact-phone')),
    );
    expect(field.controller?.text, '677123456');
    expect(find.byKey(const ValueKey('payment-phone')), findsNothing);
  });

  testWidgets('cash checkout requires a contact number before ordering',
      (tester) async {
    final state = AppState(demoMode: true);
    await _pump(tester, state, const CheckoutScreen());
    final before = state.orders.length;

    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Enter a contact number so we can reach you and recover this order.',
      ),
      findsOneWidget,
    );
    expect(state.orders, hasLength(before));

    await tester.enterText(
      find.byKey(const ValueKey('contact-phone')),
      '677 12 34 56',
    );
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(state.orders, hasLength(before + 1));
    expect(state.orders.first.customerPhone, '677123456');
  });

  testWidgets('recovery sheet pulls up an order and announces it',
      (tester) async {
    final repo = _RecoveryRepo(order: _recoveredOrder());
    final state = AppState(demoMode: true, repository: repo);
    await _pump(
      tester,
      state,
      const Scaffold(body: OrdersScreen()),
    );

    await tester.tap(find.byKey(const ValueKey('recover-order')));
    await tester.pumpAndSettle();
    expect(find.text('Recover an order'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('recover-order-code')),
      'GD-ABC123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('recover-order-phone')),
      '671 23 45 67',
    );
    await tester.tap(find.byKey(const ValueKey('recover-order-submit')));
    await tester.pumpAndSettle();

    expect(state.orderById(_recoveredId), isNotNull);
    expect(find.text('Order GD-ABC123 recovered'), findsOneWidget);
  });

  testWidgets('recovery sheet is localised in French', (tester) async {
    final state = AppState(demoMode: true)
      ..setLanguage(AppLanguage.fr);
    await _pump(
      tester,
      state,
      const Scaffold(body: OrdersScreen()),
    );

    expect(find.text('Retrouver'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recover-order')));
    await tester.pumpAndSettle();

    expect(find.text('Retrouver une commande'), findsOneWidget);
    expect(find.text('Numéro sur la commande'), findsOneWidget);
    expect(find.text('Retrouver ma commande'), findsOneWidget);
  });

  testWidgets('dispatch shows extras-only orders and every rider',
      (tester) async {
    const secondRider = Rider(
      id: 'rider-2',
      name: 'Blessing T.',
      bikePlate: 'SW 999 AA',
      phone: '+237677999888',
    );
    final state = AppState(
      demoMode: true,
      dispatch: MockDispatchGateway(
        orders: [_extrasOrder()],
        riders: const [demoRider, secondRider],
      ),
    );
    expect(await state.unlockDispatch('2370'), isTrue);

    await _pump(tester, state, const DispatchScreen());

    expect(find.textContaining('Extras only'), findsOneWidget);
    expect(find.textContaining('Gas ('), findsNothing);
    expect(find.text('Riders on shift'), findsOneWidget);
    expect(find.text('Blessing T.'), findsOneWidget);
  });
}
