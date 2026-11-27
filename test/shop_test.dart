import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/shop_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      // A fresh key drops the previous Navigator route stack between pumps.
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _orderNow(WidgetTester tester) async {
  // Cash checkout requires a contact number; wallets use their own field.
  final contact = find.byKey(const ValueKey('contact-phone'));
  if (contact.evaluate().isNotEmpty) {
    await tester.enterText(contact, '677123456');
    await tester.pump();
  }
  await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

ShopItem _item(String nameEn) =>
    demoShopItems.firstWhere((item) => item.nameEn == nameEn);

void main() {
  testWidgets('shop adds and removes accessory quantities', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();

    await _pump(tester, state, const ShopScreen());

    expect(find.text('Shop & Extras'), findsOneWidget);
    expect(find.text('Reinforced Gas Hose Pipe'), findsOneWidget);
    expect(find.text('No extras added yet'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('shop-add-shop-hose-pipe')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('shop-plus-shop-hose-pipe')),
    );
    await tester.pumpAndSettle();

    expect(state.cartCount, 2);
    expect(state.cartTotalFcfa, 3000);
    expect(find.text('2'), findsWidgets);

    await tester.tap(
      find.byKey(const ValueKey('shop-minus-shop-hose-pipe')),
    );
    await tester.pumpAndSettle();
    expect(state.quantityFor('shop-hose-pipe'), 1);

    await tester.tap(
      find.byKey(const ValueKey('shop-add-shop-hose-clamps')),
    );
    await tester.pumpAndSettle();
    expect(state.cartCount, 2);
    expect(state.cartTotalFcfa, 2000);

    // Emptying the cart also drops the extras-only checkout mode.
    await tester.tap(
      find.byKey(const ValueKey('shop-minus-shop-hose-pipe')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('shop-minus-shop-hose-clamps')),
    );
    await tester.pumpAndSettle();

    expect(state.cartCount, 0);
    expect(state.hasCart, isFalse);
    expect(state.accessoriesOnly, isFalse);
    expect(find.text('No extras added yet'), findsOneWidget);
  });

  testWidgets(
      'extras bundle with a refill through checkout, tracking and Orders',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);
    state.addShopItem(_item('Reinforced Gas Hose Pipe'));
    state.addShopItem(_item('Lighter / Igniter'));
    state.addShopItem(_item('Lighter / Igniter'));
    expect(state.cartTotalFcfa, 2100);

    await _pump(tester, state, const CheckoutScreen());

    // 7,900 gas + 2,100 extras = 10,000; Molyko delivery adds 800.
    expect(find.text('Subtotal:'), findsOneWidget);
    expect(find.text('10,000 FCFA'), findsOneWidget);
    expect(find.text('10,800 FCFA'), findsOneWidget);
    expect(find.text('Reinforced Gas Hose Pipe ×1'), findsOneWidget);
    expect(find.text('Lighter / Igniter ×2'), findsOneWidget);
    expect(find.text('1-to-1 Exchange'), findsOneWidget);

    await _orderNow(tester);

    final order = state.orders.first;
    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(order.hasGas, isTrue);
    expect(order.accessories.length, 2);
    expect(order.accessoriesTotalFcfa, 2100);
    expect(order.subtotalFcfa, 10000);
    expect(order.totalFcfa, 10800);
    expect(order.quantity, 1);
    // The extras travel with the refill on the same tricycle.
    expect(
      find.textContaining('Extras · Reinforced Gas Hose Pipe ×1'),
      findsOneWidget,
    );
    expect(find.text('2,100 FCFA'), findsOneWidget);

    // Orders history keeps the accessory lines and their prices.
    await _pump(tester, state, const Scaffold(body: OrdersScreen()));
    expect(find.text('Reinforced Gas Hose Pipe ×1'), findsOneWidget);
    expect(find.text('Lighter / Igniter ×2'), findsOneWidget);
    expect(find.text('1,500 FCFA'), findsWidgets);
    expect(find.text('600 FCFA'), findsOneWidget);

    // Loose extras are cleared once the order exists.
    expect(state.hasCart, isFalse);
  });

  testWidgets('extras can be ordered on their own without a cylinder',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);

    await _pump(tester, state, const ShopScreen());
    await tester.tap(
      find.byKey(const ValueKey('shop-add-shop-regulator')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('shop-checkout-only')));
    await tester.pumpAndSettle();

    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(state.accessoriesOnly, isTrue);

    // Rebuild a clean route stack for the rest of the flow.
    await _pump(tester, state, const CheckoutScreen());
    expect(find.text('Extras only'), findsOneWidget);
    expect(find.text('Slide to Order Extras'), findsOneWidget);
    expect(find.text('Tradex (12.5 KG) x 1'), findsNothing);
    // The regulator line and the extras-only subtotal are both 2,500.
    expect(find.text('2,500 FCFA'), findsNWidgets(2));
    expect(find.text('3,300 FCFA'), findsOneWidget);

    await _orderNow(tester);

    final order = state.orders.first;
    expect(order.hasGas, isFalse);
    expect(order.quantity, 0);
    expect(order.productId, isEmpty);
    expect(order.accessories.single.nameEn, 'Regulator / Valve Head');
    expect(order.subtotalFcfa, 2500);
    expect(order.totalFcfa, 3300);
    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(find.text('2,500 FCFA'), findsWidgets);

    await _pump(tester, state, const Scaffold(body: OrdersScreen()));
    expect(find.text('Extras only'), findsOneWidget);
    expect(find.text('Regulator / Valve Head ×1'), findsOneWidget);
  });

  testWidgets('shop copy and item names switch between EN and FR',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();

    // Tall enough for every section: the French names wrap more, so the
    // household header falls below a phone-height viewport.
    await _pump(
      tester,
      state,
      const ShopScreen(),
      size: const Size(430, 1600),
    );
    expect(find.text('Shop & Extras'), findsOneWidget);
    expect(find.text('Gas parts'), findsOneWidget);
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('Household'), findsOneWidget);
    expect(find.text('Reinforced Gas Hose Pipe'), findsOneWidget);
    expect(find.text('Add'), findsWidgets);

    state.setLanguage(AppLanguage.fr);
    await tester.pumpAndSettle();

    expect(find.text('Boutique & extras'), findsOneWidget);
    expect(find.text('Pièces gaz'), findsOneWidget);
    expect(find.text('Cuisine'), findsOneWidget);
    expect(find.text('Maison'), findsOneWidget);
    expect(find.text('Tuyau de gaz renforcé'), findsOneWidget);
    expect(find.text('Ajouter'), findsWidgets);

    const en = GazStrings(AppLanguage.en);
    const fr = GazStrings(AppLanguage.fr);
    expect(en.shopCategory('household'), 'Household');
    expect(fr.shopCategory('household'), 'Maison');
    expect(en.shopItemName(_item('Hose Clamp Set')), 'Hose Clamp Set');
    expect(fr.shopItemName(_item('Hose Clamp Set')), 'Jeu de colliers de serrage');
  });

  test('accessory lines survive an order payload round trip', () {
    final order = Order(
      id: 'GD-9001',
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
      createdAt: DateTime(2026, 11, 26, 9, 30),
      accessories: const [
        AccessoryLine(
          itemId: 'shop-hose-pipe',
          nameEn: 'Reinforced Gas Hose Pipe',
          nameFr: 'Tuyau de gaz renforcé',
          category: 'accessories',
          unitPriceFcfa: 1500,
          quantity: 2,
        ),
      ],
    );

    final restored = Order.fromJson(order.toJson());
    expect(restored.accessories.single.quantity, 2);
    expect(restored.accessories.single.totalFcfa, 3000);
    expect(restored.subtotalFcfa, 10900);
    expect(restored.totalFcfa, 11700);
  });
}
