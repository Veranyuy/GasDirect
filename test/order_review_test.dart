import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/order_mapper.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/order_review.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _SentReview = ({
  String orderId,
  int depotRating,
  int? riderRating,
  String? comment,
});

/// Serves the orders under test and records reviews, or refuses like the
/// database does for a delivery that already has one.
class _ReviewRepo extends MockGasRepository {
  _ReviewRepo({this.orders = const [], this.refusal});

  final List<Order> orders;
  final Object? refusal;
  final List<_SentReview> sent = [];

  @override
  Future<List<Order>> fetchOrders() async => List.of(orders);

  @override
  Future<void> submitReview({
    required String orderId,
    required int depotRating,
    int? riderRating,
    String? comment,
  }) async {
    final problem = refusal;
    if (problem != null) throw problem;
    sent.add((
      orderId: orderId,
      depotRating: depotRating,
      riderRating: riderRating,
      comment: comment,
    ));
  }
}

Order _order({
  String id = 'GD-9001',
  OrderStatus status = OrderStatus.delivered,
  String distributorId = 'dep-buea',
  String? riderId = 'rider-emmanuel',
  OrderReview? review,
}) => Order(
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
  city: 'Buea',
  distributorId: distributorId,
  riderId: riderId,
  review: review,
  createdAt: DateTime(2026, 11, 29, 9),
);

Future<AppState> _state(_ReviewRepo repo) async {
  final state = AppState(demoMode: true, repository: repo);
  await state.refreshOrders();
  return state;
}

Future<void> _pump(WidgetTester tester, AppState state, Widget screen) async {
  await tester.binding.setSurfaceSize(const Size(390, 900));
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

  group('the delivered order comes first', () {
    test('a review only opens for a delivered order with a depot', () {
      expect(_order().canReview, isTrue);
      expect(_order(status: OrderStatus.arrived).canReview, isFalse);
      expect(_order(distributorId: '').canReview, isFalse);
      expect(
        _order(review: const OrderReview(depotRating: 5)).canReview,
        isFalse,
      );
    });

    test('the embedded review survives the row mapper', () {
      final reviewed = orderFromRow({
        'id': 'order-1',
        'quantity': 1,
        'unit_price_fcfa': 7900,
        'delivery_fee_fcfa': 800,
        'order_status': 'delivered',
        'distributor_id': 'dep-buea',
        'rider_id': 'rider-1',
        'created_at': '2026-11-29T09:00:00Z',
        'review': {
          'depot_rating': 4,
          'rider_rating': 5,
          'comment': 'On time.',
          'created_at': '2026-11-29T10:00:00Z',
        },
      });

      expect(reviewed.canReview, isFalse);
      expect(reviewed.review?.depotRating, 4);
      expect(reviewed.review?.riderRating, 5);
      expect(reviewed.review?.comment, 'On time.');
    });
  });

  group('ratings come from reviews, not the seeded columns', () {
    test('a depot shows the live average and its count', () {
      final depot = Distributor.fromJson({
        'id': 'dep-buea',
        'business_name': 'Molyko Gas Hub',
        'rating': 5.0,
        'rating_summary': {'rating': 4.2, 'review_count': 19},
      });

      expect(depot.rating, 4.2);
      expect(depot.ratingCount, 19);
    });

    test('an unreviewed depot has nothing to show', () {
      final depot = Distributor.fromJson({
        'id': 'dep-new',
        'business_name': 'New Gas Point',
        'rating': 5.0,
      });

      expect(depot.ratingCount, 0);
    });

    test('the rider card reads the flat RPC columns', () {
      final rider = Rider.fromJson({
        'id': 'rider-1',
        'rider_name': 'Emmanuel N.',
        'bike_plate': 'SW 451 BH',
        'rating': 4.3,
        'review_count': 3,
      });

      expect(rider.rating, 4.3);
      expect(rider.ratingCount, 3);
    });
  });

  testWidgets('a delivered order is rated from the Orders list', (
    tester,
  ) async {
    final repo = _ReviewRepo(orders: [_order()]);
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    final rate = find.byKey(const ValueKey('orders-rate-GD-9001'));
    expect(rate, findsOneWidget);

    await tester.tap(rate);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rate-order-sheet')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rate-depot-5')));
    await tester.tap(find.byKey(const ValueKey('rate-rider-4')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('rate-order-comment')),
      'Fast and polite.',
    );
    await tester.tap(find.byKey(const ValueKey('rate-order-submit')));
    await tester.pumpAndSettle();

    expect(repo.sent.single.orderId, 'GD-9001');
    expect(repo.sent.single.depotRating, 5);
    expect(repo.sent.single.riderRating, 4);
    expect(repo.sent.single.comment, 'Fast and polite.');
    expect(state.orders.single.review?.depotRating, 5);
    expect(find.byKey(const ValueKey('rate-order-sheet')), findsNothing);
    expect(find.text('Thanks — your review is in.'), findsOneWidget);
    expect(find.byKey(const ValueKey('orders-rate-GD-9001')), findsNothing);
  });

  testWidgets('an order with no rider rates the depot alone', (tester) async {
    final repo = _ReviewRepo(orders: [_order(riderId: null)]);
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    await tester.tap(find.byKey(const ValueKey('orders-rate-GD-9001')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rate-rider-5')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('rate-depot-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rate-order-submit')));
    await tester.pumpAndSettle();

    expect(repo.sent.single.riderRating, isNull);
    expect(repo.sent.single.depotRating, 4);
  });

  testWidgets('a duplicate review is explained and the sheet closes', (
    tester,
  ) async {
    final repo = _ReviewRepo(
      orders: [_order()],
      refusal: const ReviewException(alreadyReviewed: true),
    );
    final state = await _state(repo);
    await _pump(tester, state, const OrdersScreen());

    await tester.tap(find.byKey(const ValueKey('orders-rate-GD-9001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rate-depot-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rate-order-submit')));
    await tester.pumpAndSettle();

    expect(repo.sent, isEmpty);
    expect(find.text('You already reviewed this delivery.'), findsOneWidget);
    expect(find.byKey(const ValueKey('rate-order-sheet')), findsNothing);
  });
}
