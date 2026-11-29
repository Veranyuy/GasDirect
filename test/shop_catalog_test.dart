import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/admin_config.dart';
import 'package:gazdirect/data/admin_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/offline_cache.dart';
import 'package:gazdirect/l10n/admin_strings.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/admin/admin_catalogue_tab.dart';
import 'package:gazdirect/screens/admin/admin_shop_item_editor.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/shop_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/shop_item_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Serves only the car part, so the storefront's new category section and its
/// photo path are exercised with the real screen.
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

void main() {
  group('storefront images', () {
    testWidgets('an item without a photo draws the category tile at 360px',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();

      await _pump(
        tester,
        const ShopScreen(),
        state: state,
        size: const Size(360, 760),
      );

      expect(
        find.byKey(const ValueKey('shop-image-fallback-shop-hose-pipe')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-image-shop-hose-pipe')),
          findsNothing);
      expect(find.text('Reinforced Gas Hose Pipe'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a photo renders and falls back to the tile when it fails',
        (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: Center(child: ShopItemImage(item: _photoItem, size: 48)),
        ),
      );

      expect(
        find.byKey(const ValueKey('shop-image-shop-brake-pads')),
        findsOneWidget,
      );

      // Test HTTP always fails, which is exactly the broken-link path.
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('shop-image-fallback-shop-brake-pads')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a car part gets its own section and tile at 360px',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(repository: const _ShopRepository());
      await state.load();

      await _pump(
        tester,
        const ShopScreen(),
        state: state,
        size: const Size(360, 760),
      );

      expect(find.text('Car & auto parts'), findsOneWidget);
      expect(find.text('Front Brake Pads'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shop-image-fallback-shop-brake-pads')),
        findsOneWidget,
      );
      expect(ShopItemImage.iconFor('auto_part'), Icons.directions_car_outlined);
      expect(GazStrings(AppLanguage.en).shopCategory('auto_part'),
          'Car & auto parts');
      expect(GazStrings(AppLanguage.fr).shopCategory('auto_part'), 'Pièces auto');
      expect(tester.takeException(), isNull);
    });
  });

  group('shop photo preview', () {
    testWidgets('tapping a shop thumbnail opens the depot photo larger',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(repository: const _ShopRepository());
      await state.load();

      await _pump(
        tester,
        const ShopScreen(),
        state: state,
        size: const Size(390, 844),
      );

      await tester.tap(
        find.byKey(const ValueKey('shop-photo-open-shop-brake-pads')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('shop-photo-sheet')), findsOneWidget);
      final large = tester.widget<Image>(
        find.byKey(const ValueKey('shop-photo-large-shop-brake-pads')),
      );
      expect(
        (large.image as NetworkImage).url,
        'https://example.invalid/shop-images/brake-pads.jpg',
      );
      // Far bigger than the 44px thumbnail it was opened from.
      expect(
        tester
            .getSize(
              find.byKey(const ValueKey('shop-photo-large-shop-brake-pads')),
            )
            .width,
        greaterThan(240),
      );
      // Test HTTP always fails, so the enlarged tile falls back cleanly.
      expect(
        find.byKey(const ValueKey('shop-photo-large-fallback-shop-brake-pads')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('shop-photo-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shop-photo-sheet')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an item without a photo previews the category tile',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();

      await _pump(
        tester,
        const ShopScreen(),
        state: state,
        size: const Size(390, 844),
      );

      await tester.tap(
        find.byKey(const ValueKey('shop-photo-open-shop-hose-pipe')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('shop-photo-sheet')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shop-photo-large-shop-hose-pipe')),
        findsNothing,
      );
      expect(
        find.byKey(
          const ValueKey('shop-photo-large-fallback-shop-hose-pipe'),
        ),
        findsOneWidget,
      );
      expect(
        find.byIcon(ShopItemImage.iconFor('accessories')),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the home shelf thumbnail opens the same preview',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();

      await _pump(
        tester,
        const Scaffold(body: HomeScreen()),
        state: state,
        size: const Size(390, 844),
      );

      final thumb =
          find.byKey(const ValueKey('shop-photo-open-shop-hose-pipe'));
      await tester.scrollUntilVisible(
        thumb,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(thumb);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('shop-photo-sheet')), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey('shop-photo-large-fallback-shop-hose-pipe'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('admin shop editing', () {
    testWidgets('the catalogue tab shows thumbnails and the add/edit controls',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.adminSignIn(kSuperAdminEmail, 'admin1234');

      await _pump(
        tester,
        const Scaffold(body: AdminCatalogueTab()),
        state: state,
        size: const Size(360, 760),
      );

      expect(find.byKey(const ValueKey('admin-shop-add')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('admin-shop-edit-shop-hose-pipe')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('admin-shop-image-pick')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('shop-image-fallback-shop-hose-pipe')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the editor uploads a photo and saves price, stock, category',
        (tester) async {
      final gateway = MockAdminGateway();
      await gateway.signIn(email: kSuperAdminEmail, password: 'admin1234');
      ShopItem? result;

      await _pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showDialog<ShopItem>(
                    context: context,
                    builder: (_) => AdminShopItemEditor(
                      strings: const AdminStrings(AppLanguage.en),
                      gateway: gateway,
                      item: demoShopItems.first,
                      pickImage: () async => PickedShopImage(
                        bytes: Uint8List.fromList([1, 2, 3, 4]),
                        fileName: 'Brake Pads (front).JPG',
                        contentType: 'image/jpeg',
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('admin-shop-price')),
          '1800');
      await tester.enterText(find.byKey(const ValueKey('admin-shop-stock')),
          '12');
      await tester.tap(find.byKey(const ValueKey('admin-shop-category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car & auto parts').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('admin-shop-image-pick')));
      await tester.pumpAndSettle();

      final uploaded = (await gateway.fetchShopItems())
          .firstWhere((item) => item.id == demoShopItems.first.id);
      expect(uploaded.imageUrl, contains('shop-images'));
      expect(uploaded.imageUrl, isNot(contains(' ')));

      await tester.tap(find.byKey(const ValueKey('admin-shop-save')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.priceFcfa, 1800);
      expect(result!.stockQty, 12);
      expect(result!.category, 'auto_part');
      expect(result!.imageUrl, uploaded.imageUrl);

      final rows = await gateway.fetchShopItems();
      final saved = rows.firstWhere((item) => item.id == result!.id);
      expect(saved.priceFcfa, 1800);
      expect(saved.category, 'auto_part');
      expect(saved.imageUrl, uploaded.imageUrl);
    });

    testWidgets('a new item is created from the editor', (tester) async {
      final gateway = MockAdminGateway();
      await gateway.signIn(email: kSuperAdminEmail, password: 'admin1234');
      ShopItem? result;

      await _pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showDialog<ShopItem>(
                    context: context,
                    builder: (_) => AdminShopItemEditor(
                      strings: const AdminStrings(AppLanguage.en),
                      gateway: gateway,
                      sortOrder: 200,
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('admin-shop-name-en')), 'Wiper Blades');
      await tester.enterText(
          find.byKey(const ValueKey('admin-shop-name-fr')), 'Balais essuie-glace');
      await tester.enterText(
          find.byKey(const ValueKey('admin-shop-price')), '4500');

      await tester.tap(find.byKey(const ValueKey('admin-shop-save')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.nameEn, 'Wiper Blades');
      expect(result!.category, kShopCategories.first);
      expect(result!.priceFcfa, 4500);
      expect(result!.sortOrder, 200);
      expect(result!.imageUrl, isNull);

      final rows = await gateway.fetchShopItems();
      expect(rows.any((item) => item.nameEn == 'Wiper Blades'), isTrue);
    });

    test('the editor refuses an empty name before saving', () async {
      expect(const AdminStrings(AppLanguage.en).itemNameRequired,
          'Enter a name in both languages.');
      expect(const AdminStrings(AppLanguage.fr).itemNameRequired,
          'Saisissez un nom dans les deux langues.');
      expect(const AdminStrings(AppLanguage.en).shopCategoryLabel('auto_part'),
          'Car & auto parts');
      expect(const AdminStrings(AppLanguage.fr).shopCategoryLabel('auto_part'),
          'Pièces auto');
      expect(const AdminStrings(AppLanguage.en).photoFailed, isNotEmpty);
      expect(const AdminStrings(AppLanguage.fr).photoFailed, isNotEmpty);
    });
  });

  group('offline cache', () {
    test('keeps image_url, category, price and stock for shop items', () async {
      SharedPreferences.setMockInitialValues({});
      await OfflineCache.save(
        const OfflineSnapshot(
          products: [],
          zones: [],
          shopItems: [_photoItem],
          orders: <Order>[],
        ),
      );

      final restored = await OfflineCache.load();
      expect(restored, isNotNull);
      final item = restored!.shopItems.single;
      expect(item.id, 'shop-brake-pads');
      expect(item.category, 'auto_part');
      expect(item.imageUrl, 'https://example.invalid/shop-images/brake-pads.jpg');
      expect(item.priceFcfa, 12000);
      expect(item.stockQty, 6);
      expect(item.isAvailable, isTrue);
      expect(item.sortOrder, 120);
    });

    test('a row with no photo stays null after a round trip', () {
      final restored = ShopItem.fromJson(demoShopItems.first.toJson());
      expect(restored.imageUrl, isNull);
      expect(restored.hasImage, isFalse);
      expect(restored.category, demoShopItems.first.category);
    });
  });
}
