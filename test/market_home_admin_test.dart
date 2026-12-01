import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/market_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/depot_listing.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/admin/admin_distributors_tab.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/main_shell.dart';
import 'package:gazdirect/screens/market_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No national catalogue standing in for a depot's own prices.
class _EmptyCatalogueRepository extends GasRepository {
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
  }) async => null;

  @override
  Future<void> confirmDelivery(String orderId) async {}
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
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

Distributor _depot({
  required String id,
  required String name,
  required String city,
  double? lat,
  double? lng,
  bool featured = false,
  String? tagline,
  DistributorApproval approval = DistributorApproval.approved,
  List<String> brands = const ['Tradex'],
  String? registration,
}) => Distributor(
  id: id,
  businessName: name,
  city: city,
  phone: '+237677451823',
  neighborhood: 'Molyko',
  depotAddress: 'Opposite the university gate',
  latitude: lat,
  longitude: lng,
  brandsCarried: brands,
  approvalStatus: approval,
  isFeatured: featured,
  featuredTagline: tagline,
  registrationNumber: registration,
);

AppState _state(MockDistributorGateway market) => AppState(
  market: market,
  repository: const _EmptyCatalogueRepository(),
  demoMode: false,
  mobileMoneyEnabled: false,
);

/// A Buea customer, so Limbe (about 17 km away) is a cross-city depot.
void _locateInBuea(AppState state) => state.confirmLocation(
  landmark: 'Molyko, Buea',
  latitude: 4.148,
  longitude: 9.293,
);

/// A gateway whose depot read can be held open, so the Market's loading state
/// can be seen before its list arrives.
class _GatedMarket extends MockDistributorGateway {
  _GatedMarket(
    this.gate, {
    super.distributors,
    super.zones,
    super.products,
    super.shopItems,
  });

  final Future<void> gate;

  @override
  Future<List<DepotListing>> listings({String? city}) async {
    await gate;
    return super.listings(city: city);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('nearest depot fallback', () {
    test('a lone depot in another city is the nearest available one', () async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-limbe',
            name: 'Limbe Coastal Gas',
            city: 'Limbe',
            lat: 4.021,
            lng: 9.214,
          ),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      _locateInBuea(state);

      // Buea has no depot at all, yet the list is not empty.
      expect(state.city, 'Buea');
      expect(state.hasLocalDepots, isFalse);
      expect(state.approvedDepotCount, 1);
      expect(state.shouldSurfaceNearestElsewhere, isTrue);
      expect(state.marketListings, hasLength(1));

      final nearest = state.nearestAvailableDepot!;
      expect(nearest.depot.id, 'dep-limbe');
      expect(nearest.depot.city, 'Limbe');
      expect(state.distanceTo(nearest), greaterThan(10));
    });

    test('approving a closer depot re-ranks the market at once', () async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-limbe',
            name: 'Limbe Coastal Gas',
            city: 'Limbe',
            lat: 4.021,
            lng: 9.214,
          ),
          _depot(
            id: 'dep-tiko',
            name: 'Tiko Road Gas',
            city: 'Tiko',
            lat: 4.074,
            lng: 9.360,
            approval: DistributorApproval.pending,
          ),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      _locateInBuea(state);

      expect(state.approvedDepotCount, 1);
      expect(state.marketListings.single.depot.id, 'dep-limbe');

      // The platform console approves the closer Tiko depot, and the customer
      // list refreshes without a relaunch.
      await market.setApproval('dep-tiko', DistributorApproval.approved);
      await state.refreshDistributor();

      expect(state.approvedDepotCount, 2);
      final ranked = state.marketListings;
      expect(ranked.first.depot.id, 'dep-tiko');
      expect(
        state.distanceTo(ranked.first)!,
        lessThan(state.distanceTo(ranked.last)!),
      );
    });

    test(
      'browsing another city keeps the device fix, so distances survive',
      () async {
        final market = MockDistributorGateway(
          distributors: [
            _depot(
              id: 'dep-buea',
              name: 'Molyko Gas Hub',
              city: 'Buea',
              lat: 4.148,
              lng: 9.293,
            ),
            _depot(
              id: 'dep-limbe',
              name: 'Limbe Coastal Gas',
              city: 'Limbe',
              lat: 4.021,
              lng: 9.214,
            ),
          ],
          zones: const [],
          products: const [],
          shopItems: const [],
        );
        final state = _state(market);
        await state.loadMarketplace();
        // A device fix, not a confirmed address: the phone knows where the
        // customer stands, whatever city they are browsing.
        state.applyLocationFix(4.148, 9.293);
        expect(state.marketListings.first.depot.id, 'dep-buea');

        await state.setCity('Limbe');

        // The old city's address is gone, but the phone still knows where the
        // customer stands, so the list stays measured from there.
        expect(state.zoneName, isEmpty);
        expect(state.hasLocationFix, isTrue);
        expect(state.marketListings.first.depot.id, 'dep-buea');
        expect(state.distanceTo(state.marketListings.last), isNotNull);
      },
    );

    testWidgets('Market names the nearest depot, its city and distance', (
      tester,
    ) async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-limbe',
            name: 'Limbe Coastal Gas',
            city: 'Limbe',
            lat: 4.021,
            lng: 9.214,
          ),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      _locateInBuea(state);
      await _pump(tester, state, const Scaffold(body: MarketScreen()));

      final strings = MarketStrings(AppLanguage.en);
      final km = state.distanceTo(state.nearestAvailableDepot!)!;
      expect(
        find.byKey(const ValueKey('market-nearest-notice')),
        findsOneWidget,
      );
      expect(
        find.text(
          strings.nearestAvailableLine(strings.distanceLabel(km), 'Limbe'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('market-city-dep-limbe')),
        findsOneWidget,
      );
      // Approved, but no refill price published yet.
      expect(
        find.byKey(const ValueKey('market-setting-up-dep-limbe')),
        findsOneWidget,
      );
    });
  });

  group('Market tab', () {
    testWidgets('brand chips and search narrow the depot list', (tester) async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-buea',
            name: 'Molyko Gas Hub',
            city: 'Buea',
            brands: const ['Tradex', 'Total'],
          ),
          _depot(
            id: 'dep-limbe',
            name: 'Limbe Coastal Gas',
            city: 'Limbe',
            brands: const ['Bocom'],
          ),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      await _pump(tester, state, const Scaffold(body: MarketScreen()));

      expect(
        find.byKey(const ValueKey('market-depot-dep-buea')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('market-depot-dep-limbe')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('market-brand-Bocom')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('market-depot-dep-limbe')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('market-depot-dep-buea')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('market-brand-all')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('market-search')),
        'hub',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('market-depot-dep-buea')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('market-depot-dep-limbe')),
        findsNothing,
      );
    });

    testWidgets('the Market spins while its first read runs, not "no depot"', (
      tester,
    ) async {
      final gate = Completer<void>();
      final market = _GatedMarket(
        gate.future,
        distributors: [
          _depot(id: 'dep-buea', name: 'Molyko Gas Hub', city: 'Buea'),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: MarketScreen()),
          ),
        ),
      );
      final pending = state.loadMarketplace();
      await tester.pump();

      final strings = MarketStrings(AppLanguage.en);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(strings.noDepotsAtAll), findsNothing);
      expect(find.text(strings.marketUnavailable), findsNothing);

      gate.complete();
      await pending;
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('market-depot-dep-buea')),
        findsOneWidget,
      );
    });

    testWidgets('a failed depot read offers a retry, not a "no depot" claim', (
      tester,
    ) async {
      final state = AppState(
        market: const UnavailableDistributorGateway(),
        repository: const _EmptyCatalogueRepository(),
        demoMode: false,
        mobileMoneyEnabled: false,
      );
      await state.loadMarketplace();
      expect(state.marketLoading, isFalse);
      expect(state.marketLoaded, isFalse);

      await _pump(tester, state, const Scaffold(body: MarketScreen()));

      final strings = MarketStrings(AppLanguage.en);
      expect(find.text(strings.marketUnavailable), findsOneWidget);
      expect(find.byKey(const ValueKey('market-retry')), findsOneWidget);
      expect(find.text(strings.noDepotsAtAll), findsNothing);
    });

    testWidgets(
      'an empty platform says so instead of promising nearby depots',
      (tester) async {
        final market = MockDistributorGateway(
          distributors: const [],
          zones: const [],
          products: const [],
          shopItems: const [],
        );
        final state = _state(market);
        await state.loadMarketplace();
        await _pump(tester, state, const Scaffold(body: MarketScreen()));

        final strings = MarketStrings(AppLanguage.en);
        expect(find.text(strings.noDepotsAtAll), findsOneWidget);
        expect(find.text(strings.noDepotHereYet('Buea')), findsNothing);
      },
    );
  });

  group('Home featured adverts', () {
    testWidgets('only featured depots appear in the sponsor shelf', (
      tester,
    ) async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-feature',
            name: 'Molyko Gas Hub',
            city: 'Buea',
            featured: true,
            tagline: 'Free delivery this week',
          ),
          _depot(id: 'dep-plain', name: 'Buea Town Gas', city: 'Buea'),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      _locateInBuea(state);
      await _pump(tester, state, const Scaffold(body: HomeScreen()));

      final strings = MarketStrings(AppLanguage.en);
      expect(
        find.byKey(const ValueKey('featured-depot-dep-feature')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('featured-badge-dep-feature')),
        findsOneWidget,
      );
      expect(find.text(strings.featuredBadge), findsWidgets);
      expect(find.text('Free delivery this week'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('featured-depot-dep-plain')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('browse-market-cta')), findsOneWidget);
    });

    testWidgets('Home explains an empty platform instead of a bare CTA', (
      tester,
    ) async {
      final market = MockDistributorGateway(
        distributors: const [],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      await _pump(tester, state, const Scaffold(body: HomeScreen()));

      final strings = MarketStrings(AppLanguage.en);
      expect(find.text(strings.noDepotsAtAll), findsOneWidget);
      expect(find.byKey(const ValueKey('browse-market-cta')), findsOneWidget);
    });

    testWidgets('the Home CTA opens the Market tab', (tester) async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(id: 'dep-buea', name: 'Molyko Gas Hub', city: 'Buea'),
          _depot(id: 'dep-limbe', name: 'Limbe Coastal Gas', city: 'Limbe'),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
      );
      final state = _state(market);
      await state.loadMarketplace();
      await _pump(tester, state, const MainShell());

      // The Market tab is offstage until the CTA asks the shell to switch.
      expect(find.byKey(const ValueKey('market-search')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('browse-market-cta')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('market-search')), findsOneWidget);
    });
  });

  group('Admin distributor details', () {
    testWidgets('the sheet shows the application, its owner and the actions', (
      tester,
    ) async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-buea',
            name: 'Molyko Gas Hub',
            city: 'Buea',
            lat: 4.148,
            lng: 9.293,
            approval: DistributorApproval.pending,
          ),
        ],
        zones: const [],
        products: const [],
        shopItems: const [],
        ownerDistributorId: 'dep-buea',
        ownerEmailsByDepot: {'dep-buea': 'owner@gazdirect.cm'},
      );
      final state = _state(market);
      await _pump(
        tester,
        state,
        const Scaffold(body: AdminDistributorsTab()),
        size: const Size(390, 1400),
      );

      await tester.tap(find.byKey(const ValueKey('view-details-dep-buea')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('admin-depot-details')), findsOneWidget);
      expect(find.text('owner@gazdirect.cm'), findsOneWidget);
      expect(find.text('4.14800, 9.29300'), findsOneWidget);
      // No NIU/RCCM was submitted.
      expect(find.text('Not provided'), findsWidgets);
      expect(
        find.byKey(const ValueKey('admin-details-approve')),
        findsOneWidget,
      );

      // Paid placement is toggled here, and Home's featured shelf picks it up.
      await tester.ensureVisible(
        find.byKey(const ValueKey('admin-featured-toggle')),
      );
      await tester.tap(find.byKey(const ValueKey('admin-featured-toggle')));
      await tester.pumpAndSettle();
      expect((await market.mine())!.isFeatured, isTrue);

      // Approving from the sheet makes the depot live for customers, and the
      // paid placement then leads Home's featured shelf.
      await tester.ensureVisible(
        find.byKey(const ValueKey('admin-details-approve')),
      );
      await tester.tap(find.byKey(const ValueKey('admin-details-approve')));
      await tester.pumpAndSettle();
      expect((await market.mine())!.isApproved, isTrue);
      expect(state.approvedDepotCount, 1);
      expect(
        state.featuredListings.map((listing) => listing.depot.id),
        contains('dep-buea'),
      );
    });

    testWidgets('the sheet lists every submitted cylinder, extra and zone', (
      tester,
    ) async {
      final market = MockDistributorGateway(
        distributors: [
          _depot(
            id: 'dep-buea',
            name: 'Molyko Gas Hub',
            city: 'Buea',
            lat: 4.148,
            lng: 9.293,
            approval: DistributorApproval.pending,
          ),
        ],
        zones: const [
          DeliveryZone(
            id: 'zone-molyko',
            name: 'Molyko, Buea',
            feeFcfa: 800,
            latitude: 4.148,
            longitude: 9.293,
            city: 'Buea',
            distributorId: 'dep-buea',
          ),
        ],
        products: const [
          GasProduct(
            id: 'gas-tradex-12-5',
            brand: 'Tradex',
            sizeKg: 12.5,
            priceFcfa: 7900,
            newCylinderPriceFcfa: 21000,
            accentValue: 0xFF1C6DD0,
            cylinderValue: 0xFF1C6DD0,
            distributorId: 'dep-buea',
          ),
        ],
        shopItems: const [
          ShopItem(
            id: 'shop-regulator',
            nameEn: 'Regulator',
            nameFr: 'Détendeur',
            category: 'gas_accessory',
            priceFcfa: 2500,
            stockQty: 4,
            isAvailable: true,
            sortOrder: 0,
            distributorId: 'dep-buea',
          ),
        ],
        ownerDistributorId: 'dep-buea',
      );
      final state = _state(market);
      await _pump(
        tester,
        state,
        const Scaffold(body: AdminDistributorsTab()),
        size: const Size(390, 1800),
      );

      await tester.tap(find.byKey(const ValueKey('view-details-dep-buea')));
      await tester.pumpAndSettle();

      // Everything the depot submitted is listed, so the owner can verify every
      // price and fee before approving it.
      expect(find.text('Tradex • 12.5 KG'), findsOneWidget);
      expect(find.textContaining('7900'), findsOneWidget);
      expect(find.textContaining('21000'), findsOneWidget);
      expect(find.text('Regulator'), findsOneWidget);
      expect(find.textContaining('2500'), findsOneWidget);
      // The profile's neighbourhood and the zone submitted for delivery.
      expect(find.text('Molyko'), findsNWidgets(2));
      expect(find.textContaining('Delivery 800 FCFA'), findsOneWidget);
    });
  });
}
