import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/admin_config.dart';
import 'package:gazdirect/data/admin_service.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/rider_service.dart';
import 'package:gazdirect/models/cash_reconciliation.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/cash_handover_card.dart';

const Rider riderA = Rider(
  id: 'rider-a',
  name: 'Emmanuel N.',
  bikePlate: 'SW 451 BH',
  phone: '+237677451821',
  city: 'Buea',
  distributorId: 'dep-buea',
);

const Rider riderB = Rider(
  id: 'rider-b',
  name: 'Grace M.',
  bikePlate: 'SW 310 LT',
  phone: '+237655778899',
  city: 'Limbe',
  distributorId: 'dep-limbe',
);

Order _order({
  required String id,
  String? riderId,
  Rider? rider,
  String distributorId = 'dep-buea',
  OrderStatus status = OrderStatus.delivered,
  PaymentMethod paymentMethod = PaymentMethod.cashOnDelivery,
  DateTime? createdAt,
  int unitPriceFcfa = 7900,
  int deliveryFeeFcfa = 800,
}) => Order(
  id: id,
  productId: 'tradex-12-5',
  brand: 'Tradex',
  sizeKg: 12.5,
  quantity: 1,
  unitPriceFcfa: unitPriceFcfa,
  deliveryFeeFcfa: deliveryFeeFcfa,
  zoneName: 'Molyko Zone',
  landmark: "Bong's Hostel, 2nd floor, black gate",
  latitude: 4.148,
  longitude: 9.293,
  paymentMethod: paymentMethod,
  paymentStatus: paymentMethod == PaymentMethod.cashOnDelivery
      ? PaymentStatus.paid
      : PaymentStatus.pending,
  status: status,
  rawStatus: status.id,
  customerPhone: '677123456',
  city: 'Buea',
  distributorId: distributorId,
  riderId: riderId ?? rider?.id,
  rider: rider,
  createdAt: createdAt ?? DateTime(2026, 11, 30, 10, 30),
);

void main() {
  group('CashReconciliation.forDay', () {
    final day = DateTime(2026, 11, 30);

    test('counts only delivered cash orders for the day and rider', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA, riderB],
        orders: [
          _order(id: 'cash-today', rider: riderA),
          // Mobile money is settled by the gateway, not handed over.
          _order(
            id: 'momo-today',
            rider: riderA,
            paymentMethod: PaymentMethod.mtnMomo,
          ),
          // Still out for delivery.
          _order(id: 'en-route', rider: riderA, status: OrderStatus.enRoute),
          // Another day's cash belongs to that day's handover.
          _order(
            id: 'cash-yesterday',
            rider: riderA,
            createdAt: DateTime(2026, 11, 29, 18),
          ),
          // Someone else's depot.
          _order(id: 'cash-limbe', rider: riderB, distributorId: 'dep-limbe'),
          // Nobody to hand it over.
          _order(id: 'no-rider'),
        ],
        distributorId: 'dep-buea',
      );

      expect(report.lines, hasLength(1));
      final line = report.lines.single;
      expect(line.riderId, riderA.id);
      expect(line.cashDueFcfa, 8700);
      expect(line.cashOrders, 1);
      expect(line.isConfirmed, isFalse);
      expect(line.varianceState, CashVarianceState.unconfirmed);
      // The rider's 8,700 plus the 8,700 nobody was assigned to hand over.
      expect(report.totalDueFcfa, 17400);
      expect(report.totalHandedOverFcfa, 0);
      expect(report.unconfirmed, hasLength(1));
      expect(report.unassignedOrders, 1);
      expect(report.unassignedDueFcfa, 8700);
      expect(report.hasUnassigned, isTrue);
    });

    test('a rider with no depot belongs to the depot being reconciled', () {
      const depotless = Rider(
        id: 'rider-depotless',
        name: 'Paul T.',
        bikePlate: 'SW 882 CD',
        phone: '+237699112233',
      );
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [depotless, riderB],
        orders: [
          _order(id: 'cash-depotless', rider: depotless),
          _order(id: 'cash-limbe', rider: riderB, distributorId: 'dep-limbe'),
        ],
        distributorId: 'dep-buea',
        depotNames: const {'dep-buea': 'Molyko Gas Hub'},
      );

      expect(report.lines, hasLength(1));
      expect(report.lines.single.distributorId, 'dep-buea');
      expect(report.lines.single.distributorName, 'Molyko Gas Hub');
    });

    test('classifies short, balanced and over handovers', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA, riderB],
        orders: [
          _order(id: 'cash-a', rider: riderA),
          _order(
            id: 'cash-b',
            rider: riderB,
            distributorId: 'dep-limbe',
            unitPriceFcfa: 6500,
            deliveryFeeFcfa: 2500,
          ),
        ],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 30, 19),
            amountFcfa: 8000,
            varianceFcfa: -700,
          ),
          CashHandover(
            riderId: riderB.id,
            day: DateTime(2026, 11, 30, 19),
            amountFcfa: 9500,
            varianceFcfa: 500,
          ),
        ],
      );

      final short = report.lines.firstWhere(
        (line) => line.riderId == riderA.id,
      );
      expect(short.varianceFcfa, -700);
      expect(short.varianceState, CashVarianceState.short);
      expect(report.shorts, hasLength(1));

      final over = report.lines.firstWhere((line) => line.riderId == riderB.id);
      expect(over.varianceFcfa, 500);
      expect(over.varianceState, CashVarianceState.over);
      expect(report.totalVarianceFcfa, -200);
      expect(report.confirmedCount, 2);

      expect(report.byDepot.keys, containsAll(['dep-buea', 'dep-limbe']));
    });

    test('surfaces cash owed by a rider who left the roster', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderB],
        orders: [_order(id: 'cash-gone', rider: riderA)],
        distributorId: 'dep-buea',
      );

      expect(report.lines, hasLength(1));
      expect(report.lines.single.riderId, riderA.id);
      expect(report.lines.single.cashDueFcfa, 8700);
    });

    test('a handover confirms even when the due is zero', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA],
        orders: const [],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: day,
            amountFcfa: 500,
            varianceFcfa: 500,
          ),
        ],
      );

      expect(report.lines, hasLength(1));
      expect(report.lines.single.varianceState, CashVarianceState.over);
      expect(report.lines.single.varianceFcfa, 500);
    });

    test('a confirmed handover keeps the variance it was stamped with', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA],
        orders: [
          // The order was corrected after the rider handed the cash over.
          _order(id: 'cash-a', rider: riderA, unitPriceFcfa: 9000),
        ],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: day,
            amountFcfa: 8000,
            varianceFcfa: -700,
          ),
        ],
      );

      final line = report.lines.single;
      expect(line.cashDueFcfa, 9800);
      expect(line.varianceFcfa, -700);
      expect(line.varianceState, CashVarianceState.short);
      expect(report.totalVarianceFcfa, -700);
    });

    test('a handover from another day does not settle today', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA],
        orders: [_order(id: 'cash-a', rider: riderA)],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 29),
            amountFcfa: 8700,
          ),
        ],
      );

      expect(report.lines.single.isConfirmed, isFalse);
      expect(report.lines.single.varianceState, CashVarianceState.unconfirmed);
      expect(report.totalVarianceFcfa, 0);
    });

    test('riders yet to hand over are pending, not counted as short', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA, riderB],
        orders: [
          _order(id: 'cash-a', rider: riderA),
          _order(id: 'cash-limbe', rider: riderB, distributorId: 'dep-limbe'),
        ],
      );

      expect(report.confirmedCount, 0);
      expect(report.totalVarianceFcfa, 0);
      expect(report.shorts, isEmpty);
      expect(report.unconfirmed, hasLength(2));
    });
  });

  group('MockRiderGateway cash day', () {
    test(
      'sums the rider own delivered cash and records one handover',
      () async {
        final gateway = MockRiderGateway(
          profile: riderA,
          orders: [
            _order(id: 'cash-a', rider: riderA, createdAt: DateTime.now()),
            _order(
              id: 'momo-a',
              rider: riderA,
              paymentMethod: PaymentMethod.mtnMomo,
              createdAt: DateTime.now(),
            ),
            _order(id: 'other-rider', rider: riderB, createdAt: DateTime.now()),
          ],
        );

        final before = await gateway.cashDay();
        expect(before.cashDueFcfa, 8700);
        expect(before.cashOrders, 1);
        expect(before.isConfirmed, isFalse);

        final handover = await gateway.confirmCashHandover(
          amountFcfa: 8000,
          note: 'Short on change',
        );
        expect(handover.varianceFcfa, -700);
        expect(handover.orderCount, 1);

        final after = await gateway.cashDay();
        expect(after.isConfirmed, isTrue);
        expect(after.handedOverFcfa, 8000);
        expect(after.varianceState, CashVarianceState.short);

        await expectLater(
          gateway.confirmCashHandover(amountFcfa: 8700),
          throwsA(
            isA<RiderException>().having(
              (error) => error.failure,
              'failure',
              RiderFailure.rejected,
            ),
          ),
        );
      },
    );

    test('a rider who has not been approved cannot confirm', () async {
      final gateway = MockRiderGateway(
        profile: const Rider(
          id: 'rider-pending',
          name: 'New Rider',
          bikePlate: 'SW 000 AA',
          phone: '+237600000000',
          approvalStatus: RiderApproval.pending,
        ),
      );

      await expectLater(
        gateway.cashDay(),
        throwsA(
          isA<RiderException>().having(
            (error) => error.failure,
            'failure',
            RiderFailure.notApproved,
          ),
        ),
      );
    });
  });

  group('MockDistributorGateway cash day', () {
    test('reconciles only the owner depot riders and handovers', () async {
      final gateway = MockDistributorGateway(
        ownerDistributorId: 'dep-limbe',
        orders: [
          _order(
            id: 'cash-limbe',
            rider: riderB,
            distributorId: 'dep-limbe',
            createdAt: DateTime.now(),
          ),
        ],
        handovers: [
          CashHandover(
            riderId: riderB.id,
            day: cashDayOf(DateTime.now()),
            amountFcfa: 9000,
            varianceFcfa: 300,
          ),
        ],
      );

      final report = await gateway.cashDay('dep-limbe');
      expect(report.lines, hasLength(1));
      expect(report.lines.single.riderName, riderB.name);
      expect(report.lines.single.distributorName, 'Limbe Coastal Gas');
      expect(report.lines.single.varianceState, CashVarianceState.over);
      expect(report.totalHandedOverFcfa, 9000);
    });

    test('refuses another depot reconciliation', () async {
      final gateway = MockDistributorGateway(ownerDistributorId: 'dep-limbe');

      await expectLater(
        gateway.cashDay('dep-buea'),
        throwsA(
          isA<DistributorException>().having(
            (error) => error.failure,
            'failure',
            DistributorFailure.forbidden,
          ),
        ),
      );
    });
  });

  group('MockAdminGateway cash day', () {
    test('needs an admin session and aggregates every depot', () async {
      final gateway = MockAdminGateway(
        riders: [riderA, riderB],
        orders: [
          _order(id: 'cash-a', rider: riderA, createdAt: DateTime.now()),
          _order(
            id: 'cash-b',
            rider: riderB,
            distributorId: 'dep-limbe',
            createdAt: DateTime.now(),
          ),
        ],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: cashDayOf(DateTime.now()),
            amountFcfa: 8700,
            varianceFcfa: 0,
          ),
        ],
      );

      await expectLater(
        gateway.cashDay(),
        throwsA(
          isA<AdminActionException>().having(
            (error) => error.code,
            'code',
            'not_signed_in',
          ),
        ),
      );

      await gateway.signIn(email: kSuperAdminEmail, password: 'admin1234');
      final report = await gateway.cashDay();

      expect(report.lines, hasLength(2));
      expect(report.totalDueFcfa, 8700 + 8700);
      expect(report.totalHandedOverFcfa, 8700);
      // Rider B has not handed over yet: pending, not short.
      expect(report.totalVarianceFcfa, 0);
      expect(report.confirmedCount, 1);
      expect(report.byDepot.keys, containsAll(['dep-buea', 'dep-limbe']));
    });
  });

  group('CashHandoverCard', () {
    testWidgets('confirms the handover and then reads as settled', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final gateway = MockRiderGateway(
        profile: riderA,
        orders: [
          _order(id: 'cash-a', rider: riderA, createdAt: DateTime.now()),
        ],
      );
      final state = AppState(riders: gateway, demoMode: true);
      var changed = 0;
      final before = await gateway.cashDay();

      Widget card(RiderCashDay day) => GazScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: CashHandoverCard(day: day, onChanged: () => changed++),
          ),
        ),
      );

      await tester.pumpWidget(card(before));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('cash-handover-card')), findsOneWidget);
      expect(find.text('Cash due'), findsOneWidget);
      expect(find.byKey(const ValueKey('cash-handover-open')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cash-handover-open')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('cash-handover-amount')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('cash-handover-submit')));
      await tester.pumpAndSettle();

      expect(find.text('Handover confirmed'), findsOneWidget);
      expect(changed, 1);

      final after = await gateway.cashDay();
      expect(after.isConfirmed, isTrue);
      await tester.pumpWidget(card(after));
      await tester.pumpAndSettle();

      expect(find.text('Balanced'), findsWidgets);
      expect(find.byKey(const ValueKey('cash-handover-open')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides itself when there is no cash due', (tester) async {
      final gateway = MockRiderGateway(profile: riderA);
      final state = AppState(riders: gateway, demoMode: true);
      final day = await gateway.cashDay();

      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: CashHandoverCard(day: day)),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('cash-handover-card')), findsNothing);
    });
  });
}
