import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/order_mapper.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/order_alert.dart';
import 'package:gazdirect/models/order_decline.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/screens/distributor_portal_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accepts any valid pair, so the portal opens as a signed-in depot owner
/// without a Supabase session.
class _OwnerAuth extends AuthGateway {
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

/// Serves the customer's orders without a Supabase session.
class _OrdersRepo extends MockGasRepository {
  _OrdersRepo(this.orders);

  final List<Order> orders;

  @override
  Future<List<Order>> fetchOrders() async => List.of(orders);
}

const String _depotId = 'dep-buea';
const String _orderId = 'order-answer-1';

Order _order({
  String id = _orderId,
  String distributorId = _depotId,
  String city = 'Buea',
  String rawStatus = 'confirming',
  OrderStatus status = OrderStatus.confirmed,
  String declineCode = '',
  String declineNote = '',
}) =>
    Order(
      id: id,
      productId: 'tradex-12-5',
      brand: 'Tradex',
      sizeKg: 12.5,
      quantity: 1,
      unitPriceFcfa: 7900,
      deliveryFeeFcfa: 800,
      zoneName: 'Molyko Zone',
      landmark: "Bong's Hostel, 2nd floor, black gate",
      latitude: 4.148,
      longitude: 9.293,
      paymentMethod: PaymentMethod.cashOnDelivery,
      status: status,
      rawStatus: rawStatus,
      city: city,
      distributorId: distributorId,
      createdAt: DateTime(2026, 12, 1, 9),
      declineCode: declineCode,
      declineNote: declineNote,
    );

Future<AppState> _ownerState(List<Order> orders) async {
  final state = AppState(
    market: MockDistributorGateway(
      ownerDistributorId: _depotId,
      orders: orders,
    ),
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

Future<AppState> _customerState(List<Order> orders) async {
  final state = AppState(
    demoMode: true,
    repository: _OrdersRepo(orders),
  );
  await state.refreshOrders();
  return state;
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
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: Scaffold(body: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('mock depot gateway', () {
    test('accepts a waiting order exactly once', () async {
      final api = MockDistributorGateway(
        ownerDistributorId: _depotId,
        orders: [_order()],
      );
      final waiting = _order();
      expect(waiting.awaitingDepot, isTrue);

      final accepted = await api.acceptOrder(waiting);
      expect(accepted.status, OrderStatus.confirmed);
      expect(accepted.rawStatus, 'confirmed');
      expect(accepted.awaitingDepot, isFalse);
      expect(accepted.acceptedByDepot, isTrue);
      expect(accepted.depotDeclined, isFalse);

      await expectLater(
        api.acceptOrder(accepted),
        throwsA(isA<DistributorException>()),
      );
    });

    test('declines with a preset reason the customer can read', () async {
      final api = MockDistributorGateway(
        ownerDistributorId: _depotId,
        orders: [_order()],
      );

      final declined = await api.declineOrder(
        _order(),
        reason: DepotDeclineReason.outOfStock,
      );
      expect(declined.status, OrderStatus.cancelled);
      expect(declined.rawStatus, 'cancelled');
      expect(declined.depotDeclined, isTrue);
      expect(declined.declineCode, 'out_of_stock');
      expect(declined.declinedAt, isNotNull);

      await expectLater(
        api.declineOrder(
          declined,
          reason: DepotDeclineReason.noRider,
        ),
        throwsA(isA<DistributorException>()),
      );
    });

    test('an "other" reason needs a note, and stores it', () async {
      final api = MockDistributorGateway(
        ownerDistributorId: _depotId,
        orders: [_order()],
      );

      await expectLater(
        api.declineOrder(_order(), reason: DepotDeclineReason.other),
        throwsA(isA<DistributorException>()),
      );

      final declined = await api.declineOrder(
        _order(),
        reason: DepotDeclineReason.other,
        note: 'Only 6 kg bottles left in this brand',
      );
      expect(declined.declineCode, 'other');
      expect(declined.declineNote, 'Only 6 kg bottles left in this brand');
    });

    test('another depot cannot answer the order', () async {
      final api = MockDistributorGateway(
        ownerDistributorId: 'dep-limbe',
        orders: [_order()],
      );

      await expectLater(
        api.acceptOrder(_order()),
        throwsA(
          isA<DistributorException>().having(
            (error) => error.failure,
            'failure',
            DistributorFailure.forbidden,
          ),
        ),
      );
      await expectLater(
        api.declineOrder(_order(), reason: DepotDeclineReason.noRider),
        throwsA(isA<DistributorException>()),
      );
    });
  });

  group('order rows', () {
    test('a declined row carries its reason and nothing else', () {
      final order = orderFromRow({
        'id': 'a1b2c3d4-0000-4000-8000-000000000001',
        'quantity': 1,
        'subtotal_fcfa': 7900,
        'delivery_fee_fcfa': 800,
        'order_status': 'cancelled',
        'decline_code': 'no_rider',
        'decline_note': 'All riders are out',
        'declined_at': '2026-12-01T10:00:00Z',
      });

      expect(order.depotDeclined, isTrue);
      expect(order.awaitingDepot, isFalse);
      expect(order.declineCode, 'no_rider');
      expect(order.declineNote, 'All riders are out');
      expect(order.declinedAt, DateTime.utc(2026, 12, 1, 10));
    });

    test('a broadcast merge keeps the depot answer', () {
      final merged = _order().copyWith(
        status: OrderStatus.cancelled,
        rawStatus: 'cancelled',
        declineCode: 'closing_soon',
        declinedAt: DateTime.utc(2026, 12, 1, 18),
      );
      expect(merged.depotDeclined, isTrue);
      expect(merged.declineCode, 'closing_soon');
      expect(merged.declinedAt, isNotNull);
    });

    test('the decline alert is bilingual', () {
      final alert = OrderAlert(
        orderId: 'x',
        code: 'GD-ABC123',
        audience: OrderAudience.customer,
        kind: OrderAlertKind.declined,
        at: DateTime(2026, 12, 1),
      );
      expect(
        const GazStrings(AppLanguage.en).orderAlertText(alert),
        contains('declined'),
      );
      expect(
        const GazStrings(AppLanguage.fr).orderAlertText(alert),
        contains('refusé'),
      );
    });
  });

  group('distributor portal', () {
    testWidgets('accepts an incoming order from the Orders tab',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = await _ownerState([_order()]);
      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: DistributorPortalScreen(distributor: state.myDistributor!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Waiting for your answer'), findsOneWidget);
      final accept = find.byKey(const ValueKey('portal-accept-$_orderId'));
      expect(accept, findsOneWidget);
      expect(
        find.byKey(const ValueKey('portal-decline-$_orderId')),
        findsOneWidget,
      );

      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();

      expect(find.text('Order accepted'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portal-accept-$_orderId')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('portal-advance-$_orderId')),
        findsOneWidget,
      );
    });

    testWidgets('declines an incoming order with a reason', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = await _ownerState([_order()]);
      final api = state.distributorApi as MockDistributorGateway;
      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: DistributorPortalScreen(distributor: state.myDistributor!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final decline = find.byKey(const ValueKey('portal-decline-$_orderId'));
      await tester.ensureVisible(decline);
      await tester.tap(decline);
      await tester.pumpAndSettle();

      expect(find.text('Why decline this order?'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('decline-reason-no_rider')),
      );
      await tester.tap(find.byKey(const ValueKey('decline-submit')));
      await tester.pumpAndSettle();

      expect(
        find.text('Order declined — the customer is told why'),
        findsOneWidget,
      );
      final stored = (await api.orders(_depotId)).single;
      expect(stored.status, OrderStatus.cancelled);
      expect(stored.declineCode, 'no_rider');
    });

    testWidgets('"other" without a note is refused in the sheet',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = await _ownerState([_order()]);
      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: DistributorPortalScreen(distributor: state.myDistributor!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final decline = find.byKey(const ValueKey('portal-decline-$_orderId'));
      await tester.ensureVisible(decline);
      await tester.tap(decline);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('decline-reason-other')));
      await tester.tap(find.byKey(const ValueKey('decline-submit')));
      await tester.pumpAndSettle();

      // The sheet stays open with its message; the order is untouched.
      expect(
        find.text('Add a short note so the customer knows what happened.'),
        findsOneWidget,
      );
      expect(find.text('Why decline this order?'), findsOneWidget);
    });
  });

  group('customer screens', () {
    testWidgets('a waiting order reads as waiting, not confirmed',
        (tester) async {
      final state = await _customerState([_order()]);
      await _pump(tester, state, const OrdersScreen());

      expect(find.text('Awaiting depot'), findsOneWidget);
      expect(find.text('Confirmed'), findsNothing);
      expect(
        find.byKey(const ValueKey('order-decline-$_orderId')),
        findsNothing,
      );
    });

    testWidgets('a declined order shows the reason and recovers elsewhere',
        (tester) async {
      final state = await _customerState([
        _order(
          city: 'Limbe',
          status: OrderStatus.cancelled,
          rawStatus: 'cancelled',
          declineCode: 'out_of_stock',
        ),
      ]);
      expect(state.city, isNot('Limbe'));

      await _pump(tester, state, const OrdersScreen());

      expect(find.text('Declined by the depot'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order-decline-$_orderId')),
        findsOneWidget,
      );
      expect(
        find.text('Reason: Out of that cylinder brand/size'),
        findsOneWidget,
      );

      final recover = find.byKey(
        const ValueKey('order-decline-recover-$_orderId'),
      );
      await tester.ensureVisible(recover);
      await tester.tap(recover);
      await tester.pumpAndSettle();

      // Back to the depot shelf, in the city the declined order belonged to.
      expect(state.city, 'Limbe');
      expect(state.browseDepotsRequest, 1);
    });

    testWidgets('the custom note is what the customer reads', (tester) async {
      final state = await _customerState([
        _order(
          status: OrderStatus.cancelled,
          rawStatus: 'cancelled',
          declineCode: 'other',
          declineNote: 'Only 6 kg bottles left in this brand',
        ),
      ]);
      await _pump(tester, state, const OrdersScreen());

      expect(
        find.text('Reason: Only 6 kg bottles left in this brand'),
        findsOneWidget,
      );
    });

    testWidgets('tracking shows a live decline with the same way out',
        (tester) async {
      final declined = _order(
        status: OrderStatus.cancelled,
        rawStatus: 'cancelled',
        declineCode: 'no_rider',
      );
      final state = await _customerState([declined]);
      await _pump(tester, state, TrackingScreen(order: declined));

      expect(
        find.byKey(const ValueKey('order-decline-$_orderId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('order-decline-recover-$_orderId')),
        findsOneWidget,
      );
      expect(find.text('Reason: No rider available'), findsOneWidget);
    });
  });
}
