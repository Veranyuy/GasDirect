import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A city whose only depot has not published any prices yet.
class _EmptyCatalogueRepository implements GasRepository {
  const _EmptyCatalogueRepository();

  @override
  Future<List<GasProduct>> fetchProducts() async => const [];

  @override
  Future<List<DeliveryZone>> fetchZones() async => const [];

  @override
  Future<List<Order>> fetchOrders() async => const [];

  @override
  Future<List<ShopItem>> fetchShopItems() async => const [];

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

Future<void> _pump(WidgetTester tester, AppState state, Widget screen) async {
  await tester.binding.setSurfaceSize(const Size(390, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

AppState _depotWithoutPrices() {
  final market = MockDistributorGateway(
    distributors: const [
      Distributor(
        id: 'dep-douala',
        businessName: 'Akwa Gas Point',
        city: 'Douala',
        neighborhood: 'Akwa',
        phone: '+237677451823',
        approvalStatus: DistributorApproval.approved,
      ),
    ],
    products: const [],
    shopItems: const [],
    zones: const [
      DeliveryZone(
        id: 'dep-douala-akwa',
        name: 'Akwa, Douala',
        feeFcfa: 1500,
        latitude: 4.05,
        longitude: 9.7,
        city: 'Douala',
        distributorId: 'dep-douala',
      ),
    ],
  );
  return AppState(
    market: market,
    repository: const _EmptyCatalogueRepository(),
    demoMode: false,
    mobileMoneyEnabled: false,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a city with no active depot has no storefront and cannot order',
      () async {
    final state = AppState(market: MockDistributorGateway(), demoMode: true);
    await state.loadMarketplace();
    expect(state.distributors, isNotEmpty);

    await state.setCity('Bamenda');

    expect(state.distributors, isEmpty);
    expect(state.selectedDistributor, isNull);
    // The national catalogue must not stand in for a missing depot.
    expect(state.products, isEmpty);
    expect(state.shopItems, isEmpty);
    expect(state.zones, isEmpty);
    expect(state.canOrderHere, isFalse);
    expect(() => state.buildDraftOrder(), throwsStateError);
    await expectLater(state.placeOrder(), throwsStateError);
  });

  test('switching city clears the previous pin, zone and landmark', () async {
    final state = AppState(market: MockDistributorGateway(), demoMode: true);
    await state.loadMarketplace();

    await state.setCity('Limbe');
    state.confirmLocation(
      landmark: 'Down Beach jetty',
      latitude: 4.015,
      longitude: 9.210,
      zoneName: 'Down Beach, Limbe',
    );
    expect(state.zoneName, 'Down Beach, Limbe');
    expect(state.landmark, 'Down Beach jetty');

    await state.setCity('Bamenda');

    expect(state.zoneName, isEmpty);
    expect(state.landmark, isEmpty);
    expect(state.latitude, 0);
    expect(state.longitude, 0);
  });

  testWidgets('a depot without prices shows a calm empty state, not an error',
      (tester) async {
    final state = _depotWithoutPrices();
    await state.loadMarketplace();
    await state.setCity('Douala');
    expect(state.distributors, hasLength(1));
    expect(state.products, isEmpty);
    expect(state.isOffline, isFalse);

    await _pump(tester, state, const Scaffold(body: HomeScreen()));

    final t = GazStrings(AppLanguage.en);
    expect(find.text(t.catalogueEmptyBody), findsOneWidget);
    expect(find.text(t.catalogueEmptyTitle), findsOneWidget);
    // The connection copy would send the customer chasing a network fault.
    expect(find.text(t.catalogueUnavailableBody), findsNothing);
  });

  testWidgets('checkout is blocked when no depot serves the city',
      (tester) async {
    final state = AppState(market: MockDistributorGateway(), demoMode: true);
    await state.loadMarketplace();
    await state.setCity('Bamenda');

    await _pump(tester, state, const CheckoutScreen());

    final t = GazStrings(AppLanguage.en);
    expect(find.byKey(const ValueKey('checkout-unavailable')), findsOneWidget);
    expect(find.text(t.checkoutUnavailableBody), findsOneWidget);
    expect(find.text('Slide to Order Gas'), findsNothing);
  });
}
