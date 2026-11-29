import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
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
import 'package:gazdirect/widgets/shop_item_photo_sheet.dart';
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

const ShopItem _galleryItem = ShopItem(
  id: 'shop-gauge',
  nameEn: 'Valve Gauge',
  nameFr: 'Manomètre',
  category: 'auto_part',
  priceFcfa: 3500,
  stockQty: 2,
  isAvailable: true,
  sortOrder: 130,
  imageUrl: 'https://example.invalid/shop-images/gauge-front.jpg',
  imageUrls: [
    'https://example.invalid/shop-images/gauge-front.jpg',
    'https://example.invalid/shop-images/gauge-back.jpg',
    'https://example.invalid/shop-images/gauge-box.jpg',
  ],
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

/// The photo card asks camera or gallery first; take the gallery option to
/// drive the fake picker in tests.
Future<void> _pickGallery(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('shop-photo-gallery')));
  await tester.pumpAndSettle();
}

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
          pickImage: (_) async => _jpeg,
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
    await _pickGallery(tester);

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
          pickImage: (_) async => _jpeg,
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
    await _pickGallery(tester);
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

  testWidgets('the photo card offers camera and gallery', (tester) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;
    ImageSource? sourceUsed;

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: (source) async {
            sourceUsed = source;
            return _jpeg;
          },
        ),
      ),
      state: state,
      size: const Size(390, 844),
    );

    await tester.tap(find.byKey(const ValueKey('portal-add-shop-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-photo-card')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('shop-photo-source-sheet')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('shop-photo-camera')), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-photo-gallery')), findsOneWidget);

    // A part on the shelf is photographed on the spot.
    await tester.tap(find.byKey(const ValueKey('shop-photo-camera')));
    await tester.pumpAndSettle();

    expect(sourceUsed, ImageSource.camera);
    expect(find.byKey(const ValueKey('shop-photo-preview')), findsOneWidget);
    expect(market.uploadedShopImages.single, contains('/${depot.id}/'));
    expect(market.uploadedShopImages.single, endsWith('.jpg'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('replacing or removing a photo deletes the replaced file', (
    tester,
  ) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;
    final original = await market.uploadShopImage(
      distributorId: depot.id,
      bytes: _jpeg,
      fileName: 'first photo.jpg',
    );
    final item = await market.saveShopItem(
      distributorId: depot.id,
      nameEn: 'Regulator Head',
      nameFr: 'Tête de détendeur',
      category: 'accessories',
      priceFcfa: 2500,
      stockQty: 4,
      isAvailable: true,
      imageUrl: original,
    );

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: (_) async => _jpeg,
        ),
      ),
      state: state,
      size: const Size(390, 844),
    );

    Future<void> openEditor() async {
      await _scrollTo(
        tester,
        find.byKey(ValueKey('portal-edit-shop-${item.id}')),
      );
      await tester.tap(find.byKey(ValueKey('portal-edit-shop-${item.id}')));
      await tester.pumpAndSettle();
    }

    await openEditor();
    await tester.tap(find.byKey(const ValueKey('shop-photo-replace')));
    await tester.pumpAndSettle();
    await _pickGallery(tester);
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    // The saved replacement survives; the photo it replaced is gone.
    final replaced = (await market.shopItems(depot.id))
        .firstWhere((row) => row.id == item.id);
    expect(replaced.imageUrl, isNot(original));
    expect(market.deletedShopImages, [original]);

    await openEditor();
    await tester.tap(find.byKey(const ValueKey('shop-photo-remove')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    // Removing the photo deletes the file too, not just the URL.
    final cleared = (await market.shopItems(depot.id))
        .firstWhere((row) => row.id == item.id);
    expect(cleared.imageUrl, isNull);
    expect(market.deletedShopImages, [original, replaced.imageUrl]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling a new item sweeps the photo it uploaded', (
    tester,
  ) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;
    final before = (await market.shopItems(depot.id)).length;

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: (_) async => _jpeg,
        ),
      ),
      state: state,
      size: const Size(390, 844),
    );

    await tester.tap(find.byKey(const ValueKey('portal-add-shop-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-photo-card')));
    await tester.pumpAndSettle();
    await _pickGallery(tester);
    expect(find.byKey(const ValueKey('shop-photo-preview')), findsOneWidget);
    final upload = market.uploadedShopImages.single;
    expect(market.deletedShopImages, isEmpty);

    // Dismiss the form without saving.
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('shop-photo-dropzone')), findsNothing);
    expect(market.deletedShopImages, [upload]);
    expect((await market.shopItems(depot.id)).length, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling an edit keeps the saved photo and sweeps the new one', (
    tester,
  ) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;
    final original = await market.uploadShopImage(
      distributorId: depot.id,
      bytes: _jpeg,
      fileName: 'saved.jpg',
    );
    final item = await market.saveShopItem(
      distributorId: depot.id,
      nameEn: 'Hose Clamps',
      nameFr: 'Colliers de serrage',
      category: 'accessories',
      priceFcfa: 500,
      stockQty: 20,
      isAvailable: true,
      imageUrl: original,
    );

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: (_) async => _jpeg,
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
    await tester.tap(find.byKey(const ValueKey('shop-photo-replace')));
    await tester.pumpAndSettle();
    await _pickGallery(tester);
    final replacement = market.uploadedShopImages.last;
    expect(replacement, isNot(original));

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    // The abandoned pick goes; the item's live photo stays.
    expect(market.deletedShopImages, [replacement]);
    final kept = (await market.shopItems(depot.id))
        .firstWhere((row) => row.id == item.id);
    expect(kept.imageUrl, original);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an item keeps several angles and the first is the hero', (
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
          pickImage: (_) async => _jpeg,
        ),
      ),
      state: state,
      size: const Size(390, 844),
    );

    await tester.tap(find.byKey(const ValueKey('portal-add-shop-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-photo-card')));
    await tester.pumpAndSettle();
    await _pickGallery(tester);
    await tester.tap(find.byKey(const ValueKey('shop-photo-add')));
    await tester.pumpAndSettle();
    await _pickGallery(tester);

    final front = market.uploadedShopImages[0];
    final back = market.uploadedShopImages[1];
    expect(front, isNot(back));
    expect(find.text('2/8'), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-photo-angle-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-photo-main-badge')), findsOneWidget);

    // Tapping the second angle makes it the photo the storefront shows.
    await tester.tap(find.byKey(const ValueKey('shop-photo-angle-1')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('shop-name-en')),
      'Valve Gauge',
    );
    await tester.enterText(
      find.byKey(const ValueKey('shop-name-fr')),
      'Manomètre',
    );
    await tester.enterText(
      find.byKey(const ValueKey('shop-price')),
      '3500',
    );
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    final saved = (await market.shopItems(depot.id))
        .firstWhere((item) => item.nameEn == 'Valve Gauge');
    expect(saved.photoUrls, [back, front]);
    expect(saved.heroImageUrl, back);
    expect(saved.imageUrl, back);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removing one angle keeps the others and deletes its file', (
    tester,
  ) async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final state = await _ownerState(market);
    final depot = state.myDistributor!;
    final front = await market.uploadShopImage(
      distributorId: depot.id,
      bytes: _jpeg,
      fileName: 'front.jpg',
    );
    final back = await market.uploadShopImage(
      distributorId: depot.id,
      bytes: _jpeg,
      fileName: 'back.jpg',
    );
    final item = await market.saveShopItem(
      distributorId: depot.id,
      nameEn: 'Gas Gauge',
      nameFr: 'Manomètre gaz',
      category: 'auto_part',
      priceFcfa: 3500,
      stockQty: 2,
      isAvailable: true,
      imageUrl: front,
      imageUrls: [front, back],
    );

    await _pump(
      tester,
      Scaffold(
        body: PortalCatalogueTab(
          depot: depot,
          pickImage: (_) async => _jpeg,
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
    expect(find.text('2/8'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shop-photo-angle-remove-1')));
    await tester.pumpAndSettle();
    expect(find.text('1/8'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save-shop-item')));
    await tester.pumpAndSettle();

    final kept = (await market.shopItems(depot.id))
        .firstWhere((row) => row.id == item.id);
    expect(kept.photoUrls, [front]);
    expect(kept.imageUrl, front);
    expect(market.deletedShopImages, [back]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the customer preview swipes through every angle', (
    tester,
  ) async {
    final state = AppState(repository: const _ShopRepository());
    await state.load();

    await _pump(
      tester,
      const ShopItemPhotoSheet(item: _galleryItem),
      state: state,
      size: const Size(390, 844),
    );

    // Three photos: the counter, every thumbnail and the hero keys are there.
    expect(find.text('1 / 3'), findsOneWidget);
    for (var page = 0; page < 3; page++) {
      expect(
        find.byKey(ValueKey('shop-photo-thumb-${_galleryItem.id}-$page')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('shop-photo-gallery-shop-gauge')),
        findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('shop-photo-thumb-shop-gauge-2')),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the customer sheet reads as a product detail page', (
    tester,
  ) async {
    final state = AppState(market: MockDistributorGateway(), demoMode: true);
    await state.loadMarketplace();
    await state.setCity('Limbe');
    final item = _galleryItem.copyWith(distributorId: 'dep-limbe');

    await _pump(
      tester,
      ShopItemPhotoSheet(item: item),
      state: state,
      size: const Size(390, 900),
    );

    // The photos keep the top of the sheet; the details sit under them.
    expect(
      find.byKey(const ValueKey('shop-photo-gallery-shop-gauge')),
      findsOneWidget,
    );
    expect(find.text('About this item'), findsOneWidget);
    expect(find.text('Specifications'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('shop-detail-description-shop-gauge')),
      findsOneWidget,
    );

    // The depot that really stocks it, with its open state.
    expect(find.byKey(const ValueKey('shop-detail-depot-shop-gauge')),
        findsOneWidget);
    expect(find.text('Limbe Coastal Gas'), findsWidgets);
    expect(find.text('Open'), findsOneWidget);
    // Specs are the real fields, not invented rows.
    expect(find.text('Car & auto parts'), findsOneWidget);
    expect(find.text('3 angles'), findsOneWidget);

    final addKey = const ValueKey('shop-detail-add-shop-gauge');
    await tester.ensureVisible(find.byKey(addKey));
    await tester.pumpAndSettle();
    final add = tester.widget<FilledButton>(find.byKey(addKey));
    expect(add.onPressed, isNotNull);
    await tester.tap(find.byKey(addKey));
    await tester.pumpAndSettle();
    expect(state.cartCount, 1);
    expect(find.text('1 in your cart'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sold-out item cannot be added from the detail sheet', (
    tester,
  ) async {
    final state = AppState(repository: const _ShopRepository());
    await state.load();
    final item = _galleryItem.copyWith(stockQty: 0);

    await _pump(
      tester,
      ShopItemPhotoSheet(item: item),
      state: state,
      size: const Size(390, 900),
    );

    final addKey = const ValueKey('shop-detail-add-shop-gauge');
    await tester.ensureVisible(find.byKey(addKey));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(addKey)).onPressed, isNull);

    await tester.tap(find.byKey(addKey));
    await tester.pumpAndSettle();
    expect(state.cartCount, 0);
    expect(find.text('Out of stock'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('a photo gallery survives the offline JSON round trip', () {
    final restored = ShopItem.fromJson(
      jsonDecode(jsonEncode(_galleryItem.toJson())) as Map<String, dynamic>,
    );
    expect(restored.photoUrls, _galleryItem.photoUrls);
    expect(restored.heroImageUrl, _galleryItem.heroImageUrl);

    // A row saved before the gallery existed still shows its one photo.
    final legacy = ShopItem.fromJson(const {
      'id': 'shop-legacy',
      'name_en': 'Legacy',
      'name_fr': 'Ancien',
      'category': 'accessories',
      'price_fcfa': 1000,
      'stock_qty': 1,
      'is_available': true,
      'sort_order': 0,
      'image_url': 'https://example.invalid/shop-images/legacy.jpg',
    });
    expect(legacy.photoUrls, ['https://example.invalid/shop-images/legacy.jpg']);
  });

  test('photo deletion stays inside the depot folder', () async {
    final market = MockDistributorGateway(ownerDistributorId: 'dep-limbe');
    final url = await market.uploadShopImage(
      distributorId: 'dep-limbe',
      bytes: _jpeg,
    );
    expect(shopImagePathFromUrl(url), startsWith('dep-limbe/'));
    expect(
      shopImagePathFromUrl(
        'https://yqbamwkshtofusdnsowy.supabase.co/storage/v1/object/public/'
        'shop-images/44444444-4444-4444-8444-444444444401/1764-shop-item.jpg',
      ),
      '44444444-4444-4444-8444-444444444401/1764-shop-item.jpg',
    );
    expect(
      shopImagePathFromUrl('https://example.invalid/shop-images/x.jpg'),
      isNull,
    );

    await market.deleteShopImage(distributorId: 'dep-limbe', imageUrl: url);
    expect(market.deletedShopImages, [url]);

    await expectLater(
      market.deleteShopImage(
        distributorId: 'dep-limbe',
        imageUrl: url.replaceFirst('dep-limbe/', 'dep-douala/'),
      ),
      throwsA(
        isA<DistributorException>().having(
          (error) => error.failure,
          'failure',
          DistributorFailure.forbidden,
        ),
      ),
    );

    // A URL outside the bucket has no object to remove, so it is ignored.
    await market.deleteShopImage(
      distributorId: 'dep-limbe',
      imageUrl: 'https://example.invalid/shop-images/x.jpg',
    );
    expect(market.deletedShopImages, [url]);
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
    expect(kShopItemMaxPhotos, 8);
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
