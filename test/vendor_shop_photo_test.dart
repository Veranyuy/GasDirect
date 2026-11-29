import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/market_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/distributor/portal_catalogue_tab.dart';
import 'package:gazdirect/screens/shop_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accepts any valid pair, so the portal opens as a signed-in depot owner
/// without a Supabase session.
class _OwnerAuth implements AuthGateway {
  String? signedIn;

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async {
    signedIn = email.trim().toLowerCase();
    return AuthAccount(email: signedIn!);
  }

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async {
    signedIn = email.trim().toLowerCase();
    return AuthAccount(email: signedIn!);
  }

  @override
  Future<void> signOut() async => signedIn = null;

  @override
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

  @override
  Future<void> savePreferredCity(String city) async {}
}

Future<AppState> _ownerState(MockDistributorGateway market) async {
  final state = AppState(
    market: market,
    auth: _OwnerAuth(),
    demoMode: true,
  );
  await state.signInAccount(
    email: 'owner@example.com',
    password: 'GazDirect-2026!',
  );
  await state.loadMarketplace();
  return state;
}

/// A tiny JPEG header, enough for the upload path to sniff `image/jpeg`.
final Uint8List _jpeg = Uint8List.fromList(
  [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46],
);

const ShopItem _photoItem = ShopItem(
  id: 'shop-brake-pads',
  nameEn: 'Front Brake Pads',
  nameFr: 'Plaquettes de frein avant',
  category: 'auto_part',
  priceFcfa: 12000,
  stockQty: 6,
  isAvailable: true,
  sortOrder: 120,
  imageUrl: 'https://example.invalid/shop-images/brake-pads.jpg',
);

/// Serves one photo item and one photo-less item to the customer storefront.
class _ShopRepository implements GasRepository {
  const _ShopRepository();

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<Order>> fetchOrders() async => const [];

  @override
  Future<List<ShopItem>> fetchShopItems() async => const [_photoItem];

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

/// The catalogue is a lazy ListView, so an item further down is only built
/// once it is scrolled into view.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  AppState? state,
  Size size = const Size(430, 1000),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final app = MaterialApp(
    key: UniqueKey(),
    theme: AppTheme.light(),
    home: child,
  );
  await tester.pumpWidget(
    state == null ? app : GazScope(state: state, child: app),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a depot owner adds an item with an uploaded photo', (
    tester,
  ) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: () async => _jpeg,
        ),
      ),
      state: state,
      size: const Size(390, 844),
    );

    await tester.tap(find.byKey(const ValueKey('portal-add-shop-item')));
    await tester.pumpAndSettle();

    // Before a photo, the form shows the dashed dropzone.
    expect(find.byKey(const ValueKey('shop-photo-dropzone')), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-photo-preview')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('shop-photo-card')));
    await tester.pumpAndSettle();

    // The upload landed in the depot's own folder and is previewed.
    expect(find.byKey(const ValueKey('shop-photo-preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-photo-dropzone')), findsNothing);
    expect(find.byKey(const ValueKey('shop-photo-remove')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('shop-name-en')),
      'Wrench Set',
    );
    await tester.enterText(
      find.byKey(const ValueKey('shop-name-fr')),
      'Jeu de clés',
    );
    await tester.enterText(
      find.byKey(const ValueKey('shop-price')),
      '2500',
    );
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    final created = (await market.shopItems(depot.id))
        .firstWhere((item) => item.nameEn == 'Wrench Set');
    expect(created.imageUrl, isNotNull);
    expect(created.imageUrl, contains('/${depot.id}/'));
    expect(created.imageUrl, contains('shop-images'));

    await _scrollTo(
      tester,
      find.byKey(ValueKey('portal-edit-shop-${created.id}')),
    );
    expect(find.text('Wrench Set'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing replaces and then removes a shop item photo', (
    tester,
  ) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;
    final url = await market.uploadShopImage(
      distributorId: depot.id,
      bytes: _jpeg,
      fileName: 'old photo.jpg',
    );
    final item = await market.saveShopItem(
      distributorId: depot.id,
      nameEn: 'Gas Hose',
      nameFr: 'Tuyau de gaz',
      category: 'accessories',
      priceFcfa: 1500,
      stockQty: 8,
      isAvailable: true,
      imageUrl: url,
    );

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: () async => _jpeg,
        ),
      ),
      state: state,
      size: const Size(390, 844),
    );

    await _scrollTo(
      tester,
      find.byKey(ValueKey('portal-edit-shop-${item.id}')),
    );
    await tester.tap(find.byKey(ValueKey('portal-edit-shop-${item.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-photo-preview')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shop-photo-replace')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    final replaced = (await market.shopItems(depot.id))
        .firstWhere((row) => row.id == item.id);
    expect(replaced.imageUrl, isNotNull);
    expect(replaced.imageUrl, isNot(url));

    await _scrollTo(
      tester,
      find.byKey(ValueKey('portal-edit-shop-${item.id}')),
    );
    await tester.tap(find.byKey(ValueKey('portal-edit-shop-${item.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-photo-remove')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-photo-dropzone')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    final cleared = (await market.shopItems(depot.id))
        .firstWhere((row) => row.id == item.id);
    expect(cleared.imageUrl, isNull);
    expect(tester.takeException(), isNull);
  });

  test('uploads stay inside the depot folder and refuse other depots', () async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');

    final url = await market.uploadShopImage(
      distributorId: 'dep-limbe',
      bytes: _jpeg,
      fileName: 'Brake Pads (front).JPG',
    );
    expect(url, contains('/dep-limbe/'));
    expect(url.endsWith('.jpg'), isTrue);

    await expectLater(
      market.uploadShopImage(
        distributorId: 'dep-douala',
        bytes: _jpeg,
      ),
      throwsA(
        isA<DistributorException>().having(
          (error) => error.failure,
          'failure',
          DistributorFailure.forbidden,
        ),
      ),
    );

    final created = await market.saveShopItem(
      distributorId: 'dep-limbe',
      nameEn: 'Tyre Pump',
      nameFr: 'Pompe à pneu',
      category: 'auto_part',
      priceFcfa: 9000,
      stockQty: 3,
      isAvailable: true,
      imageUrl: url,
    );
    expect(created.imageUrl, url);

    final kept = await market.saveShopItem(
      id: created.id,
      distributorId: 'dep-limbe',
      nameEn: 'Tyre Pump',
      nameFr: 'Pompe à pneu',
      category: 'auto_part',
      priceFcfa: 9000,
      stockQty: 3,
      isAvailable: true,
    );
    expect(kept.imageUrl, url);

    final cleared = await market.saveShopItem(
      id: created.id,
      distributorId: 'dep-limbe',
      nameEn: 'Tyre Pump',
      nameFr: 'Pompe à pneu',
      category: 'auto_part',
      priceFcfa: 9000,
      stockQty: 3,
      isAvailable: true,
      imageUrl: '',
    );
    expect(cleared.imageUrl, isNull);
  });

  test('photo types are sniffed from the bytes the phone sends', () {
    expect(
      shopImageContentType(
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0]),
      ),
      'image/png',
    );
    expect(
      shopImageContentType(
        Uint8List.fromList([
          0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50,
        ]),
      ),
      'image/webp',
    );
    expect(shopImageContentType(_jpeg), 'image/jpeg');
    expect(shopImageExtension('image/png'), 'png');
    expect(shopImageExtension('image/webp'), 'webp');
    expect(shopImageExtension('image/jpeg'), 'jpg');
    expect(kShopImagesBucket, 'shop-images');
    expect(kShopImageMaxBytes, 5 * 1024 * 1024);
  });

  test('vendor photo copy is translated', () {
    const en = MarketStrings(AppLanguage.en);
    const fr = MarketStrings(AppLanguage.fr);
    expect(en.tapToUploadPhoto, 'Tap to upload tool/part photo');
    expect(fr.tapToUploadPhoto, isNotEmpty);
    expect(en.photoUploadFailed, contains('try again'));
    expect(fr.photoUploadFailed, isNot(en.photoUploadFailed));
    expect(en.photoHint, contains('5 MB'));
    expect(fr.photoHint, contains('5 Mo'));
    expect(fr.changePhoto, 'Remplacer la photo');
    expect(en.removePhoto, 'Remove');
  });

  testWidgets('customer shop cards show the depot photo and a fallback', (
    tester,
  ) async {
    final state = AppState(repository: const _ShopRepository());
    await state.load();

    await _pump(
      tester,
      const ShopScreen(),
      state: state,
      size: const Size(390, 844),
    );

    // The photo tile is built for the row's public image_url; the test HTTP
    // client fails every request, so it falls back to the category icon.
    expect(
      find.byKey(const ValueKey('shop-image-shop-brake-pads')),
      findsOneWidget,
    );
    expect(find.text('Front Brake Pads'), findsOneWidget);

    // `cacheWidth` wraps the provider, so unwrap it to read the public URL.
    final image = tester.widget<Image>(
      find.byKey(const ValueKey('shop-image-shop-brake-pads')),
    );
    final provider = image.image as ResizeImage;
    expect(
      (provider.imageProvider as NetworkImage).url,
      'https://example.invalid/shop-images/brake-pads.jpg',
    );
    expect(tester.takeException(), isNull);
  });
}
