import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/market_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/depot_listing.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/models/distributor_setup.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/distributor_application_screen.dart';
import 'package:gazdirect/screens/market_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/depot_ranking.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// The one cylinder and zone every direct registration in this file sends, so
/// the depot is ready to sell the moment the platform owner approves it.
DistributorSetup _setupPayload() => const DistributorSetup(
  cylinders: [
    SetupCylinder(brand: 'Tradex', sizeKg: 12.5, refillPriceFcfa: 7900),
  ],
  zones: [SetupZone(neighborhood: 'Molyko', feeFcfa: 800)],
);

/// Taps a wizard control, scrolling it into view first.
Future<void> _tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('wizard-next')));
  await tester.pumpAndSettle();
}

/// Walks the wizard past the profile: a priced Tradex 12.5 kg refill and one
/// Molyko delivery zone, which registration requires before it may submit.
Future<void> _fillSetup(WidgetTester tester) async {
  await _next(tester);
  await _tapKey(tester, 'cyl-tradex-12-5');
  await tester.enterText(
    find.byKey(const ValueKey('cyl-refill-tradex-12-5')),
    '7900',
  );
  await _next(tester);
  await _next(tester);
  await tester.enterText(
    find.byKey(const ValueKey('zone-neighborhood-0')),
    'Molyko',
  );
  await tester.enterText(find.byKey(const ValueKey('zone-fee-0')), '800');
}

Distributor _depot({
  required String id,
  required String name,
  String city = 'Douala',
  bool isOpen = true,
  String? logoUrl,
}) => Distributor(
  id: id,
  businessName: name,
  city: city,
  phone: '+237677451823',
  approvalStatus: DistributorApproval.approved,
  isOpen: isOpen,
  logoUrl: logoUrl,
);

DepotListing _listing(Distributor depot, double? latitude, double? longitude) =>
    DepotListing(
      depot: depot,
      points: [
        if (latitude != null && longitude != null)
          (latitude: latitude, longitude: longitude),
      ],
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('nearest depot ranking', () {
    test('closest zone comes first, depots without coordinates follow', () {
      final near = _listing(_depot(id: 'a', name: 'Zeta Gas'), 4.05, 9.70);
      final far = _listing(_depot(id: 'b', name: 'Bravo Gas'), 4.20, 9.80);
      final unknown = _listing(_depot(id: 'c', name: 'Alpha Gas'), null, null);

      final ranked = rankDepotListings(
        [unknown, far, near],
        latitude: 4.051,
        longitude: 9.701,
      );

      expect(
        [for (final listing in ranked) listing.depot.businessName],
        ['Zeta Gas', 'Bravo Gas', 'Alpha Gas'],
      );
    });

    test('without a fix the alphabetical order is kept', () {
      final near = _listing(_depot(id: 'a', name: 'Zeta Gas'), 4.05, 9.70);
      final far = _listing(_depot(id: 'b', name: 'Bravo Gas'), 4.20, 9.80);
      final unknown = _listing(_depot(id: 'c', name: 'Alpha Gas'), null, null);

      final ranked = rankDepotListings([near, far, unknown]);

      expect(
        [for (final listing in ranked) listing.depot.businessName],
        ['Alpha Gas', 'Bravo Gas', 'Zeta Gas'],
      );
    });

    test('without a fix the browsing city leads, then alphabetical', () {
      final douala = _listing(
        _depot(id: 'a', name: 'Zeta Gas', city: 'Douala'),
        4.05,
        9.70,
      );
      final buea = _listing(
        _depot(id: 'b', name: 'Alpha Gas', city: 'Buea'),
        4.15,
        9.29,
      );
      final limbe = _listing(
        _depot(id: 'c', name: 'Bravo Gas', city: 'Limbe'),
        4.02,
        9.21,
      );

      final ranked = rankDepotListings([douala, limbe, buea], homeCity: 'Buea');

      expect(
        [for (final listing in ranked) listing.depot.businessName],
        ['Alpha Gas', 'Bravo Gas', 'Zeta Gas'],
      );
    });
  });

  test('a listing folds its prices and positions out of one embedded row', () {
    final listing = DepotListing.fromJson({
      'id': 'dep-1',
      'business_name': 'Akwa Gas Point',
      'city': 'Douala',
      'phone': '+237677451823',
      'approval_status': 'approved',
      'is_open': true,
      'gas_products': [
        {'refill_price_fcfa': 8000, 'is_available': true},
        {'refill_price_fcfa': 6500, 'is_available': true},
        // Sold out: its cheap price must not become the "from" price.
        {'refill_price_fcfa': 5000, 'is_available': false},
      ],
      'delivery_zones': [
        {'latitude': 4.05, 'longitude': 9.70, 'delivery_fee_fcfa': 1500},
        {'latitude': 4.06, 'longitude': 9.71, 'delivery_fee_fcfa': 1000},
      ],
    });

    expect(listing.fromPriceFcfa, 6500);
    expect(listing.deliveryFeeFcfa, 1000);
    expect(listing.points, hasLength(2));
    expect(listing.distanceKmFrom(4.05, 9.70), closeTo(0, 0.001));
  });

  testWidgets('cards show photo fallback, availability, price and distance', (
    tester,
  ) async {
    final market = MockDistributorGateway(
      distributors: [
        _depot(id: 'dep-near', name: 'Nearby Gas'),
        _depot(
          id: 'dep-far',
          name: 'Far Gas',
          isOpen: false,
          logoUrl:
              'https://mock.supabase.co/storage/v1/object/public/'
              'depot-images/dep-far/depot.jpg',
        ),
      ],
      products: [
        const GasProduct(
          id: 'p-near',
          brand: 'Tradex',
          sizeKg: 12.5,
          priceFcfa: 7500,
          accentValue: 0xFFFF5A1F,
          cylinderValue: 0xFF1C6DD0,
          distributorId: 'dep-near',
        ),
        const GasProduct(
          id: 'p-far',
          brand: 'Total',
          sizeKg: 12.5,
          priceFcfa: 9000,
          accentValue: 0xFFE23A2E,
          cylinderValue: 0xFF1C6DD0,
          distributorId: 'dep-far',
        ),
      ],
      shopItems: const [],
      zones: const [
        DeliveryZone(
          id: 'z-near',
          name: 'Akwa, Douala',
          feeFcfa: 1200,
          latitude: 4.05,
          longitude: 9.70,
          city: 'Douala',
          distributorId: 'dep-near',
        ),
        DeliveryZone(
          id: 'z-far',
          name: 'Bonabéri, Douala',
          feeFcfa: 2000,
          latitude: 4.20,
          longitude: 9.80,
          city: 'Douala',
          distributorId: 'dep-far',
        ),
      ],
    );
    final state = AppState(
      market: market,
      repository: const _EmptyCatalogueRepository(),
      demoMode: false,
      mobileMoneyEnabled: false,
    );
    await state.loadMarketplace();
    await state.setCity('Douala');
    state.confirmLocation(
      landmark: 'Akwa market',
      latitude: 4.051,
      longitude: 9.701,
      zoneName: 'Akwa, Douala',
    );

    await _pump(tester, state, const Scaffold(body: MarketScreen()));

    final strings = MarketStrings(AppLanguage.en);
    expect(find.text(strings.refillFrom(7500)), findsOneWidget);
    expect(find.text(strings.refillFrom(9000)), findsOneWidget);
    expect(find.text(strings.deliveryFeeLabel(1200)), findsOneWidget);
    expect(find.text(strings.openNow), findsOneWidget);
    expect(find.text(strings.closedNow), findsOneWidget);
    expect(find.byKey(const ValueKey('depot-nearest-first')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('depot-distance-dep-near')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('depot-photo-fallback-dep-near')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('depot-photo-dep-far')), findsOneWidget);

    // Nearest first: the near depot's card sits above the far one's.
    final nearY = tester
        .getTopLeft(find.byKey(const ValueKey('open-depot-dep-near')))
        .dy;
    final farY = tester
        .getTopLeft(find.byKey(const ValueKey('open-depot-dep-far')))
        .dy;
    expect(nearY, lessThan(farY));
  });

  testWidgets('a form photo is uploaded, and a replacement drops the old one', (
    tester,
  ) async {
    final market = MockDistributorGateway(
      distributors: const [],
      products: const [],
      shopItems: const [],
      zones: const [],
      // No depot yet: this account is about to apply.
      ownerDistributorId: null,
    );
    final state = AppState(market: market, demoMode: true);
    await state.loadMarketplace();

    await _pump(
      tester,
      state,
      const DistributorApplicationScreen(
        initialCity: 'Buea',
        pickPhoto: _fakePhoto,
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('distributor-business')),
      'Molyko Gas Hub',
    );
    await tester.enterText(
      find.byKey(const ValueKey('distributor-neighborhood')),
      'Molyko',
    );
    await tester.enterText(
      find.byKey(const ValueKey('distributor-phone')),
      '677451823',
    );
    await _tapKey(tester, 'pick-depot-photo');
    expect(find.byKey(const ValueKey('depot-photo-preview')), findsOneWidget);

    // The wizard then needs a priced cylinder and a delivery zone.
    await _fillSetup(tester);
    await tester.tap(find.byKey(const ValueKey('submit-distributor')));
    await tester.pumpAndSettle();

    expect(market.uploadedDepotPhotos, hasLength(1));
    expect(state.myDistributor?.logoUrl, market.uploadedDepotPhotos.single);
    expect(state.myDistributor?.logoUrl, contains('depot-images'));
    // The first photo had nothing to replace, so nothing was deleted.
    expect(market.deletedDepotPhotos, isEmpty);

    // Saving a replacement drops the object it replaced, exactly as the
    // profile dialog's upload does, so `depot-images` keeps no orphan.
    final first = market.uploadedDepotPhotos.single;
    await state.uploadDepotPhoto(await _fakePhoto());

    expect(market.uploadedDepotPhotos, hasLength(2));
    expect(market.deletedDepotPhotos, [first]);
    expect(state.myDistributor?.logoUrl, market.uploadedDepotPhotos.last);
  });

  test('a failed delete of the replaced photo keeps the new one', () async {
    final market = _RefusingDepotPhotoDelete(
      distributors: const [],
      products: const [],
      shopItems: const [],
      zones: const [],
      ownerDistributorId: null,
    );
    final state = AppState(market: market, demoMode: true);
    await state.loadMarketplace();
    final photo = await _fakePhoto();
    final applied = await state.applyAsDistributor(
      const DistributorApplication(
        businessName: 'Old Gas',
        city: 'Buea',
        neighborhood: 'Molyko',
        depotAddress: 'Molyko',
        phone: '677451823',
        registrationNumber: 'RC/BUEA/2026-1',
      ),
      setup: _setupPayload(),
      photoBytes: photo,
    );
    final first = applied.logoUrl!;
    expect(first, contains('depot-images'));

    // The profile dialog's path: the storage delete refuses, yet the new photo
    // is saved and the row points at it.
    final saved = await state.uploadDepotPhoto(photo);

    expect(saved.logoUrl, market.uploadedDepotPhotos.last);
    expect(saved.logoUrl, isNot(first));
    expect(state.myDistributor?.logoUrl, saved.logoUrl);
  });

  test('a failed logo save deletes the photo it just uploaded', () async {
    final market = _RefusingSetLogo(
      distributors: const [],
      products: const [],
      shopItems: const [],
      zones: const [],
      ownerDistributorId: null,
    );
    final state = AppState(market: market, demoMode: true);
    await state.loadMarketplace();
    final photo = await _fakePhoto();
    final applied = await state.applyAsDistributor(
      const DistributorApplication(
        businessName: 'Old Gas',
        city: 'Buea',
        neighborhood: 'Molyko',
        depotAddress: 'Molyko',
        phone: '677451823',
        registrationNumber: 'RC/BUEA/2026-1',
      ),
      setup: _setupPayload(),
      photoBytes: photo,
    );
    final first = applied.logoUrl!;
    expect(market.deletedDepotPhotos, isEmpty);

    market.failLogo = true;
    await expectLater(
      state.uploadDepotPhoto(await _fakePhoto()),
      throwsA(isA<DistributorException>()),
    );

    // The row still shows the first photo, and the upload that could not be
    // saved was removed rather than left behind in `depot-images`.
    expect(market.uploadedDepotPhotos, hasLength(2));
    expect(market.deletedDepotPhotos, [market.uploadedDepotPhotos.last]);
    expect(state.myDistributor?.logoUrl, first);
  });

  test('a failed embed falls back to the plain approved-depot query', () async {
    final selects = <String>[];
    final client = MockClient((request) async {
      final select = request.url.queryParameters['select'] ?? '';
      selects.add(select);
      if (select.contains('gas_products')) {
        // PostgREST rejects an embed it cannot find in the schema cache.
        return http.Response(
          jsonEncode({
            'code': 'PGRST200',
            'details': 'Searched for a foreign key relationship.',
            'hint': null,
            'message':
                'Could not find a relationship between '
                "'distributors' and 'gas_products' in the schema cache",
          }),
          400,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      return http.Response(
        jsonEncode([
          {
            'id': 'dep-1',
            'business_name': 'Akwa Gas Point',
            'city': 'Douala',
            'phone': '+237677451823',
            'approval_status': 'approved',
            'is_open': true,
          },
        ]),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
        request: request,
      );
    });
    final gateway = SupabaseDistributorGateway(
      client: SupabaseClient(
        'http://127.0.0.1:54321',
        'test-anon-key',
        httpClient: client,
      ),
    );

    final listings = await gateway.listings(city: 'Douala');

    expect(selects, hasLength(2));
    expect(listings, hasLength(1));
    expect(listings.single.depot.businessName, 'Akwa Gas Point');
    expect(listings.single.fromPriceFcfa, isNull);
    expect(listings.single.deliveryFeeFcfa, isNull);
    expect(listings.single.points, isEmpty);
  });

  testWidgets('a zone centre copied on load is not a customer location', (
    tester,
  ) async {
    final market = MockDistributorGateway(
      distributors: [
        _depot(id: 'dep-near', name: 'Nearby Gas'),
        _depot(id: 'dep-far', name: 'Far Gas'),
      ],
      products: const [],
      shopItems: const [],
      zones: const [
        DeliveryZone(
          id: 'z-near',
          name: 'Akwa, Douala',
          feeFcfa: 1200,
          latitude: 4.05,
          longitude: 9.70,
          city: 'Douala',
          distributorId: 'dep-near',
        ),
      ],
    );
    final state = AppState(
      market: market,
      repository: const _EmptyCatalogueRepository(),
      demoMode: false,
      mobileMoneyEnabled: false,
    );
    await state.loadMarketplace();
    await state.setCity('Douala');
    // The depot's zone centre was copied into the pin, but nobody has located
    // the customer yet.
    expect(state.hasLocationFix, isFalse);

    await _pump(tester, state, const Scaffold(body: MarketScreen()));

    expect(find.byKey(const ValueKey('depot-nearest-first')), findsNothing);
    expect(find.byKey(const ValueKey('depot-distance-dep-near')), findsNothing);
    // Alphabetical, not nearest first: "Far Gas" has no coordinates, so a
    // distance ranking would put it last.
    final farY = tester
        .getTopLeft(find.byKey(const ValueKey('open-depot-dep-far')))
        .dy;
    final nearY = tester
        .getTopLeft(find.byKey(const ValueKey('open-depot-dep-near')))
        .dy;
    expect(farY, lessThan(nearY));
  });
}

Future<Uint8List> _fakePhoto() async =>
    Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

/// A backend whose `logo_url` write can be made to refuse after the upload
/// landed.
class _RefusingSetLogo extends MockDistributorGateway {
  _RefusingSetLogo({
    super.distributors,
    super.products,
    super.shopItems,
    super.zones,
    super.ownerDistributorId,
  });

  bool failLogo = false;

  @override
  Future<Distributor> setLogo(String id, String? url) async {
    if (failLogo) {
      throw const DistributorException(DistributorFailure.unavailable);
    }
    return super.setLogo(id, url);
  }
}

/// A backend whose storage delete refuses; the row still moves on.
class _RefusingDepotPhotoDelete extends MockDistributorGateway {
  _RefusingDepotPhotoDelete({
    super.distributors,
    super.products,
    super.shopItems,
    super.zones,
    super.ownerDistributorId,
  });

  @override
  Future<void> deleteDepotPhoto({
    required String distributorId,
    required String imageUrl,
  }) async {
    throw const DistributorException(DistributorFailure.unavailable);
  }
}
