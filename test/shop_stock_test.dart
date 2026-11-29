import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/market_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/gas_product.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/distributor/portal_catalogue_tab.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _depotId = 'dep-limbe';

/// Serves one extra whose stock the "server" owns. Placing an order takes the
/// units off it, exactly as `orders_apply_stock` does in the database.
class _StockRepository implements GasRepository {
  _StockRepository({this.stock = 5, this.soldOutError});

  int stock;

  /// Thrown by [createOrder] to mimic the trigger refusing an oversell.
  final Object? soldOutError;

  ShopItem get item => ShopItem(
        id: 'shop-hose-pipe',
        nameEn: 'Reinforced Gas Hose Pipe',
        nameFr: 'Tuyau de gaz renforcé',
        category: 'accessories',
        priceFcfa: 2500,
        stockQty: stock,
        isAvailable: true,
        sortOrder: 10,
      );

  @override
  Future<List<ShopItem>> fetchShopItems() async => [item];

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<Order>> fetchOrders() async => const [];

  @override
  Future<Order> createOrder(Order draft) async {
    final error = soldOutError;
    if (error != null) throw error;
    final sold = draft.accessories.fold(0, (sum, line) => sum + line.quantity);
    stock = stock > sold ? stock - sold : 0;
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

Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget child, {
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
        home: child,
      ),
    ),
  );
}

/// Writes a stock number through the mock gateway, the way the database ends up
/// after an order or a cancellation.
Future<ShopItem> _restock(
  MockDistributorGateway market,
  ShopItem item,
  int stock,
) =>
    market.saveShopItem(
      id: item.id,
      distributorId: _depotId,
      nameEn: item.nameEn,
      nameFr: item.nameFr,
      category: item.category,
      priceFcfa: item.priceFcfa,
      stockQty: stock,
      isAvailable: true,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the shelf follows the stock the server has left', () async {
    final repo = _StockRepository(stock: 5);
    final state = AppState(repository: repo);
    await state.load();

    final item = state.shopItems.single;
    for (var i = 0; i < 3; i++) {
      state.addShopItem(item);
    }
    expect(state.quantityFor(item.id), 3);

    // Two more sold on another phone while this cart sat open.
    repo.stock = 1;
    expect(await state.refreshShopItems(), isTrue);

    expect(state.shopItems.single.stockQty, 1);
    expect(state.quantityFor(item.id), 1);
  });

  test('an emptied item leaves the cart instead of blocking checkout', () async {
    final repo = _StockRepository(stock: 2);
    final state = AppState(repository: repo);
    await state.load();
    state.addShopItem(state.shopItems.single);
    expect(state.hasCart, isTrue);

    repo.stock = 0;
    await state.refreshShopItems();

    expect(state.hasCart, isFalse);
    expect(state.shopItems.single.inStock, isFalse);
  });

  test('placing an order shows the units the trigger took', () async {
    final repo = _StockRepository(stock: 2);
    final state = AppState(repository: repo);
    await state.load();

    final item = state.shopItems.single;
    state.addShopItem(item);
    final order = await state.placeOrder();

    // The trigger decremented in the same insert; the shelf reads it back.
    expect(order.accessories, hasLength(1));
    expect(state.shopItems.single.stockQty, 1);
    expect(state.cartCount, 0);
  });

  testWidgets('a rejected order re-reads the shelf and trims the cart',
      (tester) async {
    final repo = _StockRepository(
      stock: 3,
      soldOutError: Exception(
        'PostgrestException: insufficient stock for Reinforced Gas Hose Pipe',
      ),
    );
    final state = AppState(repository: repo);
    await state.load();

    final item = state.shopItems.single;
    for (var i = 0; i < 3; i++) {
      state.addShopItem(item);
    }
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);
    // Another customer takes all but one before this order lands.
    repo.stock = 1;

    await _pump(tester, state, const CheckoutScreen());
    await tester.pumpAndSettle();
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
    // The shelf now shows the real number, and the cart matches it.
    expect(state.shopItems.single.stockQty, 1);
    expect(state.quantityFor(item.id), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the catalogue re-reads stock when the vendor returns to it',
      (tester) async {
    final market = MockDistributorGateway(ownerDistributorId: _depotId);
    final depot = demoDistributors().firstWhere((row) => row.id == _depotId);
    final seeded = await _restock(
      market,
      (await market.shopItems(depot.id)).first,
      7,
    );
    final t = MarketStrings(AppLanguage.en);
    String label(int qty) => '${fcfa(seeded.priceFcfa)} FCFA · '
        '${t.itemStock} $qty';

    final state = AppState(market: market, demoMode: true);
    var active = true;
    late StateSetter setHost;

    await tester.binding.setSurfaceSize(const Size(500, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      GazScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setHost = setState;
                return PortalCatalogueTab(depot: depot, active: active);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(label(7)), findsOneWidget);

    // The vendor is on another tab while customers buy five of them.
    setHost(() => active = false);
    await tester.pumpAndSettle();
    await _restock(market, seeded, 2);

    setHost(() => active = true);
    await tester.pumpAndSettle();

    expect(find.text(label(2)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing starts from the stock the server has now',
      (tester) async {
    final market = MockDistributorGateway(ownerDistributorId: _depotId);
    final depot = demoDistributors().firstWhere((row) => row.id == _depotId);
    final seeded = await _restock(
      market,
      (await market.shopItems(depot.id)).first,
      8,
    );
    final state = AppState(market: market, demoMode: true);

    await _pump(
      tester,
      state,
      Scaffold(body: PortalCatalogueTab(depot: depot)),
      size: const Size(500, 1600),
    );
    await tester.pumpAndSettle();

    // A sale lands after the tab loaded its rows.
    await _restock(market, seeded, 3);

    await tester.tap(find.byKey(ValueKey('portal-edit-shop-${seeded.id}')));
    await tester.pumpAndSettle();

    // The form opens on the number the shelf really has, so saving it restores
    // nothing that was already sold.
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('shop-stock')),
    );
    expect(field.controller?.text, '3');
    expect(tester.takeException(), isNull);
  });
}
