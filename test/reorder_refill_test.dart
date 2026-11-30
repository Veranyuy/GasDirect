import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/refill_reminder.dart';
import 'package:gazdirect/models/shop_item.dart';
import 'package:gazdirect/models/usage_survey.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _clock = DateTime(2026, 11, 30, 9);

/// Serves a fixed order history so the tests own what "past order" means.
class _Repo extends MockGasRepository {
  const _Repo(this.orders);

  final List<Order> orders;

  @override
  Future<List<Order>> fetchOrders() async => List.of(orders);
}

UsageSurvey _survey({required int daysAgo}) => UsageSurvey(
  frequency: CookingFrequency.regular,
  sizeKg: 12.5,
  householdSize: 4,
  lastRefillAt: _clock.subtract(Duration(days: daysAgo)),
);

const AccessoryLine _hose = AccessoryLine(
  itemId: 'shop-hose-pipe',
  nameEn: 'Reinforced Gas Hose Pipe',
  nameFr: 'Tuyau de gaz renforcé',
  category: 'accessories',
  unitPriceFcfa: 1500,
  quantity: 2,
);

Order _pastOrder({
  String id = 'past-1',
  String productId = 'tradex-12-5',
  String brand = 'Tradex',
  double sizeKg = 12.5,
  int quantity = 2,
  int unitPriceFcfa = 7900,
  String zoneName = 'Molyko Zone',
  String landmark = 'Mile 17 junction, blue gate',
  double latitude = 4.15,
  double longitude = 9.29,
  PaymentMethod payment = PaymentMethod.cashOnDelivery,
  OrderStatus status = OrderStatus.delivered,
  List<AccessoryLine> accessories = const [_hose],
  String distributorId = '',
}) => Order(
  id: id,
  productId: productId,
  brand: brand,
  sizeKg: sizeKg,
  quantity: quantity,
  unitPriceFcfa: unitPriceFcfa,
  deliveryFeeFcfa: 800,
  zoneName: zoneName,
  landmark: landmark,
  latitude: latitude,
  longitude: longitude,
  paymentMethod: payment,
  status: status,
  createdAt: DateTime(2026, 11, 12, 9),
  accessories: accessories,
  city: 'Buea',
  distributorId: distributorId,
);

Future<AppState> _state(
  List<Order> orders, {
  bool mobileMoneyEnabled = false,
  UsageSurvey? survey,
  DateTime Function()? clock,
}) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState(
    demoMode: true,
    clock: clock ?? () => _clock,
    repository: _Repo(orders),
    mobileMoneyEnabled: mobileMoneyEnabled,
  );
  await state.refreshOrders();
  if (survey != null) await state.saveUsageSurvey(survey);
  return state;
}

Widget _orders(AppState state) => GazScope(
  state: state,
  child: MaterialApp(
    theme: AppTheme.light(),
    home: const Scaffold(body: OrdersScreen()),
  ),
);

Future<void> _pumpOrders(
  WidgetTester tester,
  AppState state, {
  Size size = const Size(420, 1200),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_orders(state));
  await tester.pumpAndSettle();
}

void main() {
  group('one-tap reorder', () {
    test('repeats the cylinder, extras and delivery details', () async {
      // Wallet ordering is on, so copying cash proves the method came over.
      final state = await _state([_pastOrder()], mobileMoneyEnabled: true);
      expect(state.paymentMethod, PaymentMethod.mtnMomo);

      final ok = await state.reorderFrom(_pastOrder());

      expect(ok, isTrue);
      expect(state.selectedProduct.id, 'tradex-12-5');
      expect(state.quantity, 2);
      expect(state.cartCount, 2);
      expect(state.cartLines.single.itemId, 'shop-hose-pipe');
      expect(state.landmark, 'Mile 17 junction, blue gate');
      expect(state.zoneName, 'Molyko, Buea');
      expect(state.paymentMethod, PaymentMethod.cashOnDelivery);

      final draft = state.buildDraftOrder();
      expect(draft.zoneName, 'Molyko Zone');
      expect(draft.deliveryFeeFcfa, 800);
      expect(draft.totalFcfa, 7900 * 2 + 1500 * 2 + 800);
    });

    test('follows the depot that fulfilled the order', () async {
      final state = await _state([]);
      await state.loadMarketplace();

      final ok = await state.reorderFrom(_pastOrder(distributorId: 'dep-buea'));

      expect(ok, isTrue);
      expect(state.selectedDistributor?.id, 'dep-buea');
    });

    test(
      'refuses a cylinder the depot no longer sells, keeping the cart',
      () async {
        final state = await _state([
          _pastOrder(
            productId: 'gaspro-50',
            brand: 'GasPro',
            sizeKg: 50,
            quantity: 1,
            accessories: const [],
          ),
        ]);
        state.addShopItem(demoShopItems.first);
        expect(state.cartCount, 1);

        final ok = await state.reorderFrom(
          _pastOrder(
            productId: 'gaspro-50',
            brand: 'GasPro',
            sizeKg: 50,
            quantity: 1,
            accessories: const [],
          ),
        );

        expect(ok, isFalse);
        expect(state.quantity, 1);
        expect(state.cartCount, 1);
      },
    );

    test('repeats an extras-only order without a cylinder', () async {
      final state = await _state([_pastOrder(productId: '', quantity: 0)]);

      final ok = await state.reorderFrom(
        _pastOrder(productId: '', quantity: 0),
      );

      expect(ok, isTrue);
      expect(state.accessoriesOnly, isTrue);
      expect(state.cartCount, 2);
      expect(state.gasSubtotalFcfa, 0);
      expect(state.totalFcfa, 1500 * 2 + 800);
    });

    test('an extra that is no longer stocked cannot be repeated', () async {
      final state = await _state([
        _pastOrder(
          productId: '',
          quantity: 0,
          accessories: const [
            AccessoryLine(
              itemId: 'shop-gone',
              nameEn: 'Old hose',
              nameFr: 'Vieux tuyau',
              category: 'accessories',
              unitPriceFcfa: 1000,
              quantity: 1,
            ),
          ],
        ),
      ]);

      final ok = await state.reorderFrom(
        _pastOrder(
          productId: '',
          quantity: 0,
          accessories: const [
            AccessoryLine(
              itemId: 'shop-gone',
              nameEn: 'Old hose',
              nameFr: 'Vieux tuyau',
              category: 'accessories',
              unitPriceFcfa: 1000,
              quantity: 1,
            ),
          ],
        ),
      );

      expect(ok, isFalse);
    });
  });

  group('refill reminder', () {
    test('the gauge nudges three days out with the last bottle attached', () {
      final reminder = RefillReminder.from(
        GasDepletion.estimate(_survey(daysAgo: 27), _clock),
        [_pastOrder()],
      );

      expect(reminder, isNotNull);
      expect(reminder!.daysLeft, 3);
      expect(reminder.sizeKg, 12.5);
      expect(reminder.order?.id, 'past-1');
    });

    test('a healthy gauge and an active refill raise no reminder', () {
      final healthy = RefillReminder.from(
        GasDepletion.estimate(_survey(daysAgo: 5), _clock),
        [_pastOrder()],
      );
      expect(healthy, isNull);

      final refilling = RefillReminder.from(
        GasDepletion.estimate(_survey(daysAgo: 27), _clock),
        [_pastOrder(status: OrderStatus.confirmed)],
      );
      expect(refilling, isNull);

      expect(RefillReminder.from(null, [_pastOrder()]), isNull);
    });

    test('dismissing waits for tomorrow', () async {
      var now = _clock;
      final state = await _state(
        [_pastOrder()],
        survey: _survey(daysAgo: 27),
        clock: () => now,
      );

      expect(state.refillReminder, isNotNull);
      await state.dismissRefillReminder();
      expect(state.refillReminder, isNull);

      now = now.add(const Duration(days: 1));
      expect(state.refillReminder, isNotNull);
    });

    testWidgets('the Orders screen shows, and hides, the reminder', (
      tester,
    ) async {
      final state = await _state([_pastOrder()], survey: _survey(daysAgo: 27));
      await _pumpOrders(tester, state);

      expect(find.byKey(const ValueKey('refill-reminder')), findsOneWidget);
      expect(
        find.text('Your gauge estimate says about 3 days of gas left.'),
        findsOneWidget,
      );
      expect(find.text('Reorder last bottle'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('refill-reminder-dismiss')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('refill-reminder')), findsNothing);
      expect(state.refillReminder, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the reminder reorders its last bottle in one tap', (
      tester,
    ) async {
      final state = await _state([_pastOrder()], survey: _survey(daysAgo: 27));
      await _pumpOrders(tester, state);

      await tester.tap(find.byKey(const ValueKey('refill-reminder-reorder')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(state.quantity, 2);
      expect(state.cartCount, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the French reminder fits a 360 px screen', (tester) async {
      final state = await _state([_pastOrder()], survey: _survey(daysAgo: 27));
      state.setLanguage(AppLanguage.fr);
      await _pumpOrders(tester, state, size: const Size(360, 1200));

      expect(find.text('Bientôt à court de gaz'), findsOneWidget);
      expect(
        find.text('Votre jauge estime qu’il reste environ 3 jours de gaz.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('reorder from the order history', () {
    testWidgets('a finished order offers Reorder and opens checkout', (
      tester,
    ) async {
      final state = await _state([_pastOrder()]);
      await _pumpOrders(tester, state);

      final button = find.byKey(const ValueKey('orders-reorder-past-1'));
      expect(button, findsOneWidget);

      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(state.quantity, 2);
      expect(state.landmark, 'Mile 17 junction, blue gate');
      expect(tester.takeException(), isNull);
    });

    testWidgets('an active order has no Reorder button', (tester) async {
      final state = await _state([
        _pastOrder(id: 'live-1', status: OrderStatus.enRoute),
      ]);
      await _pumpOrders(tester, state);

      expect(find.byKey(const ValueKey('orders-reorder-live-1')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  test('the reorder and reminder copy is French too', () {
    const fr = GazStrings(AppLanguage.fr);
    const en = GazStrings(AppLanguage.en);

    expect(fr.refillReminderTitle, 'Bientôt à court de gaz');
    expect(fr.refillReminderBody(3), contains('3 jours'));
    expect(fr.refillReminderBody(1), contains('1 jour'));
    expect(fr.refillReminderReorder, 'Recommander la dernière bouteille');
    expect(fr.refillReminderLater, 'Plus tard');
    expect(fr.reorder, 'Commander à nouveau');
    expect(fr.refillReminderBody(0), contains('vide'));

    expect(en.refillReminderBody(1), contains('1 day of gas'));
    expect(en.refillReminderBody(2), contains('2 days of gas'));
    expect(en.reorder, 'Reorder');
  });
}
