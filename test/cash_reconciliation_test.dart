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
  DateTime? deliveredAt,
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
  deliveredAt: deliveredAt,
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

    test('a delivery after midnight counts on the day it was delivered', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA],
        orders: [
          // 00:10 on 30 November in Douala, read as the UTC instant a row
          // from Postgres carries.
          _order(
            id: 'crossed-midnight',
            rider: riderA,
            createdAt: DateTime.utc(2026, 11, 29, 22, 50),
            deliveredAt: DateTime.utc(2026, 11, 29, 23, 10),
          ),
        ],
      );

      expect(report.lines.single.cashOrders, 1);
      expect(report.lines.single.cashDueFcfa, 8700);
      expect(report.unassignedOrders, 0);
    });

    test('a delivery that lands after the day belongs to the next day', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA],
        orders: [
          // 00:10 on 1 December in Douala.
          _order(
            id: 'delivered-next-day',
            rider: riderA,
            createdAt: DateTime.utc(2026, 11, 30, 22, 50),
            deliveredAt: DateTime.utc(2026, 11, 30, 23, 10),
          ),
        ],
      );

      expect(report.isEmpty, isTrue);
      expect(report.totalDueFcfa, 0);
    });

    test('an order without a delivery stamp keeps its creation day', () {
      final report = CashReconciliation.forDay(
        day: day,
        riders: const [riderA],
        orders: [_order(id: 'before-delivered-at', rider: riderA)],
      );

      expect(report.lines.single.cashOrders, 1);
      expect(report.lines.single.cashDueFcfa, 8700);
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

    test('a confirmed handover reports after its rider left the roster', () {
      final report = CashReconciliation.forDay(
        day: day,
        // The receipt's rider is no longer on the depot's roster, and the day
        // has no order left to rebuild a due from: only the handover knows.
        riders: const [riderB],
        orders: const [],
        handovers: [
          CashHandover(
            id: 'handover-gone',
            riderId: riderA.id,
            day: day,
            amountFcfa: 8700,
            varianceFcfa: 0,
            dueFcfa: 8700,
            distributorId: 'dep-buea',
          ),
        ],
        distributorId: 'dep-buea',
        depotNames: const {'dep-buea': 'Molyko Gas Hub'},
      );

      expect(report.lines, hasLength(1));
      final line = report.lines.single;
      expect(line.riderId, riderA.id);
      expect(line.handover?.id, 'handover-gone');
      expect(line.isConfirmed, isTrue);
      expect(line.distributorId, 'dep-buea');
      expect(line.distributorName, 'Molyko Gas Hub');
      expect(line.handedOverFcfa, 8700);
      expect(report.confirmedCount, 1);
      expect(report.unconfirmed, isEmpty);
      // The day still closes: the receipt's stamped due and its amount are in
      // the totals even though no rider row or order backs them any more.
      expect(report.totalDueFcfa, 8700);
      expect(report.totalHandedOverFcfa, 8700);
      expect(report.totalVarianceFcfa, 0);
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

  group('Douala business day', () {
    test('an instant is bucketed on its Douala day, not its UTC day', () {
      // 23:10Z is already 00:10 the next day in Douala.
      expect(
        businessDayOf(DateTime.utc(2026, 11, 29, 23, 10)),
        DateTime(2026, 11, 30),
      );
    });

    test('the window for a day starts at 23:00Z the evening before', () {
      final window = businessDayWindow(DateTime(2026, 11, 30));

      expect(window.start, DateTime.utc(2026, 11, 29, 23));
      expect(window.end, DateTime.utc(2026, 11, 30, 23));
    });

    test('a UTC-stamped delivery after local midnight is that day\'s cash', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [
          _order(
            id: 'utc-crossed-midnight',
            rider: riderA,
            createdAt: DateTime.utc(2026, 11, 29, 22, 30),
            deliveredAt: DateTime.utc(2026, 11, 29, 23, 10),
          ),
        ],
      );

      expect(report.lines.single.cashOrders, 1);
      expect(report.lines.single.cashDueFcfa, 8700);
    });

    test('a UTC-stamped delivery after Douala midnight is the next day', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [
          _order(
            id: 'utc-next-day',
            rider: riderA,
            createdAt: DateTime.utc(2026, 11, 30, 22, 30),
            deliveredAt: DateTime.utc(2026, 11, 30, 23, 10),
          ),
        ],
      );

      expect(report.isEmpty, isTrue);
    });
  });

  test('the cash card takes the business date the server counted', () {
    final day = RiderCashDay.fromRpc({
      'rider_id': 'rider-a',
      'business_date': '2026-12-01',
      'cash_due_fcfa': 8900,
      'cash_orders': 1,
      'handed_over_fcfa': null,
    });
    expect(day.day, DateTime(2026, 12, 1));
  });

  group('confirmed due', () {
    test('a handover keeps the due it was measured against', () {
      final day = RiderCashDay.fromRpc({
        'rider_id': 'rider-a',
        'business_date': '2026-11-30',
        'cash_due_fcfa': 9800,
        'cash_orders': 1,
        'handed_over_fcfa': 8700,
        'variance_fcfa': 0,
        'due_fcfa': 8700,
      });

      expect(day.confirmedDueFcfa, 8700);
      // The order was corrected after the handover: the live due moved, the
      // stamped variance did not.
      expect(day.cashDueFcfa, 9800);
      expect(day.varianceFcfa, 0);
      expect(day.dueDrifted, isTrue);
    });

    test('a handover whose due still matches has not drifted', () {
      final day = RiderCashDay.fromRpc({
        'rider_id': 'rider-a',
        'business_date': '2026-11-30',
        'cash_due_fcfa': 8700,
        'cash_orders': 1,
        'handed_over_fcfa': 8700,
        'variance_fcfa': 0,
        'due_fcfa': 8700,
      });

      expect(day.dueDrifted, isFalse);
    });

    test('a handover that settled no cash drifts when an order lands', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [_order(id: 'cash-a', rider: riderA)],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 30),
            amountFcfa: 0,
            dueFcfa: 0,
          ),
        ],
      );

      expect(report.lines.single.confirmedDueFcfa, 0);
      expect(report.lines.single.dueDrifted, isTrue);
    });

    test('an unconfirmed line never claims a drift', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [_order(id: 'cash-a', rider: riderA)],
      );

      expect(report.lines.single.dueDrifted, isFalse);
    });

    test('a depot line sees the due drift after an order is corrected', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [_order(id: 'cash-a', rider: riderA, unitPriceFcfa: 9000)],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 30),
            amountFcfa: 8000,
            varianceFcfa: -700,
            dueFcfa: 8700,
          ),
        ],
      );

      final line = report.lines.single;
      expect(line.cashDueFcfa, 9800);
      expect(line.confirmedDueFcfa, 8700);
      expect(line.dueDrifted, isTrue);
      expect(line.varianceFcfa, -700);
      expect(line.bookedDueFcfa, 8700);
    });

    test('a drifted day totals against the stamped due', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [_order(id: 'cash-a', rider: riderA, unitPriceFcfa: 9000)],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 30),
            amountFcfa: 8000,
            varianceFcfa: -700,
            dueFcfa: 8700,
          ),
        ],
      );

      // The row reads live and says why; the total keeps the receipt, so the
      // day's three figures still add up: handed minus due is the variance.
      expect(report.lines.single.cashDueFcfa, 9800);
      expect(report.totalDueFcfa, 8700);
      expect(report.totalHandedOverFcfa, 8000);
      expect(report.totalVarianceFcfa, -700);
      expect(
        report.totalHandedOverFcfa - report.totalDueFcfa,
        report.totalVarianceFcfa,
      );
    });

    test('confirmed, pending and riderless due split the day total', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA, riderB],
        orders: [
          _order(id: 'cash-a', rider: riderA),
          _order(id: 'cash-b', rider: riderB),
          _order(id: 'cash-no-rider'),
        ],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 30),
            amountFcfa: 8700,
            varianceFcfa: 0,
            dueFcfa: 8700,
          ),
        ],
      );

      expect(report.confirmedDueFcfa, 8700);
      expect(report.pendingDueFcfa, 8700);
      expect(report.unassignedDueFcfa, 8700);
      expect(report.totalDueFcfa, 26100);
      expect(
        report.confirmedDueFcfa +
            report.pendingDueFcfa +
            report.unassignedDueFcfa,
        report.totalDueFcfa,
      );
      // Only the confirmed part subtracts: the receipt is the only thing that
      // says what was handed over.
      expect(
        report.totalHandedOverFcfa - report.confirmedDueFcfa,
        report.totalVarianceFcfa,
      );
    });

    test('a pending rider still counts at the live due', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA, riderB],
        orders: [
          _order(id: 'cash-a', rider: riderA, unitPriceFcfa: 9000),
          _order(id: 'cash-b', rider: riderB),
        ],
        handovers: [
          CashHandover(
            riderId: riderA.id,
            day: DateTime(2026, 11, 30),
            amountFcfa: 8000,
            varianceFcfa: -700,
            dueFcfa: 8700,
          ),
        ],
      );

      expect(report.totalDueFcfa, 8700 + 8700);
      expect(report.totalVarianceFcfa, -700);
    });
  });

  group('handover corrections', () {
    test('a receipt reads the corrections filed beside it', () {
      final handover = CashHandover.fromJson({
        'id': 'h-1',
        'rider_id': riderA.id,
        'business_date': '2026-11-30',
        'amount_fcfa': 8000,
        'variance_fcfa': -700,
        'due_fcfa': 8700,
        'order_count': 1,
        'adjustments': [
          {
            'delta_fcfa': 500,
            'reason': 'cash found in the till',
            'adjusted_by_name': 'Limbe Coastal Gas',
          },
          {'delta_fcfa': -200, 'reason': 'change counted twice'},
        ],
      });

      expect(handover.id, 'h-1');
      expect(handover.isAdjusted, isTrue);
      expect(handover.adjustments.first.by, 'Limbe Coastal Gas');
      // A trail that names no signer reads the reason alone.
      expect(handover.adjustments.last.by, isNull);
      expect(handover.adjustedFcfa, 300);
      // The receipt keeps what the rider filed; the depot holds filed + delta.
      expect(handover.amountFcfa, 8000);
      expect(handover.settledAmountFcfa, 8300);
      expect(handover.settledVarianceFcfa, -400);
    });

    test('a trail read out of order still ends at the newest correction', () {
      final handover = CashHandover.fromJson({
        'id': 'h-1',
        'rider_id': riderA.id,
        'business_date': '2026-11-30',
        'amount_fcfa': 8000,
        'variance_fcfa': -700,
        'due_fcfa': 8700,
        'adjustments': [
          {
            'delta_fcfa': -200,
            'reason': 'change counted twice',
            'created_at': '2026-11-30T10:00:02Z',
          },
          {
            'delta_fcfa': 500,
            'reason': 'cash found in the till',
            'created_at': '2026-11-30T10:00:01Z',
          },
        ],
      });

      expect(handover.adjustments.map((row) => row.reason), [
        'cash found in the till',
        'change counted twice',
      ]);
      expect(handover.adjustments.last.reason, 'change counted twice');
      expect(handover.adjustedFcfa, 300);
    });

    test('a correction moves the handed figure and the variance together', () {
      final report = CashReconciliation.forDay(
        day: DateTime(2026, 11, 30),
        riders: const [riderA],
        orders: [_order(id: 'cash-a', rider: riderA)],
        handovers: [
          CashHandover(
            id: 'h-1',
            riderId: riderA.id,
            day: DateTime(2026, 11, 30),
            amountFcfa: 8000,
            varianceFcfa: -700,
            adjustments: const [
              CashHandoverAdjustment(
                deltaFcfa: 700,
                reason: 'amount mistyped',
              ),
            ],
          ),
        ],
      );

      final line = report.lines.single;
      expect(line.handedOverFcfa, 8700);
      expect(line.varianceFcfa, 0);
      expect(line.varianceState, CashVarianceState.balanced);
      expect(report.totalVarianceFcfa, 0);
      expect(
        report.totalHandedOverFcfa - report.totalDueFcfa,
        report.totalVarianceFcfa,
      );
    });

    test('the rider card reads the corrections on its receipt', () {
      final day = RiderCashDay.fromRpc({
        'rider_id': riderA.id,
        'business_date': '2026-11-30',
        'cash_due_fcfa': 8700,
        'cash_orders': 1,
        'handed_over_fcfa': 8000,
        'variance_fcfa': -700,
        'due_fcfa': 8700,
        'adjustments': [
          {'delta_fcfa': 800, 'reason': 'depot correction'},
        ],
      });

      expect(day.handedOverFcfa, 8800);
      expect(day.varianceFcfa, 100);
      expect(day.varianceState, CashVarianceState.over);
      expect(day.dueDrifted, isFalse);
    });

    test('a depot corrects a mistyped amount without rewriting it', () async {
      final gateway = MockDistributorGateway(
        ownerDistributorId: 'dep-limbe',
        riders: const [riderB],
        handovers: [
          CashHandover(
            id: 'handover-b',
            riderId: riderB.id,
            day: cashDayOf(DateTime.now()),
            amountFcfa: 8000,
            varianceFcfa: -700,
            dueFcfa: 8700,
          ),
        ],
      );

      await gateway.adjustCashHandover(
        handoverId: 'handover-b',
        amountFcfa: 8700,
        reason: 'amount mistyped at the depot',
      );

      final line = (await gateway.cashDay('dep-limbe')).lines.single;
      expect(line.handover?.amountFcfa, 8000);
      expect(line.handover?.adjustedFcfa, 700);
      expect(line.handedOverFcfa, 8700);
      expect(line.varianceFcfa, 0);
      expect(
        line.handover?.adjustments.single.reason,
        'amount mistyped at the depot',
      );
      expect(
        line.handover?.adjustments.single.by,
        'Limbe Coastal Gas',
      );
    });
  });

  test('a correction needs another amount and a reason', () {
    final handover = CashHandover(
      riderId: riderA.id,
      day: cashDayOf(DateTime.now()),
      amountFcfa: 8000,
      varianceFcfa: -700,
      dueFcfa: 8700,
    );

    expect(handover.corrected(8000, 'same amount'), isNull);
    expect(handover.corrected(8100, 'why'), isNull);
    expect(handover.corrected(-100, 'a negative amount'), isNull);
    expect(handover.corrected(8300, 'amount mistyped')?.settledAmountFcfa, 8300);
    expect(handover.adjustments, isEmpty);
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
        expect(handover.dueFcfa, 8700);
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

  test('a depot reviews an earlier day and finds its receipt', () async {
    final today = cashDayOf(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final gateway = MockDistributorGateway(
      ownerDistributorId: 'dep-limbe',
      riders: const [riderB],
      orders: [
        _order(
          id: 'cash-yesterday',
          rider: riderB,
          distributorId: 'dep-limbe',
          createdAt: yesterday.add(const Duration(hours: 10)),
          deliveredAt: yesterday.add(const Duration(hours: 11)),
        ),
      ],
      handovers: [
        CashHandover(
          id: 'handover-yesterday',
          riderId: riderB.id,
          day: yesterday,
          amountFcfa: 8000,
          varianceFcfa: -700,
          dueFcfa: 8700,
        ),
      ],
    );

    final report = await gateway.cashDay('dep-limbe', day: yesterday);

    expect(report.day, yesterday);
    expect(report.lines.single.handover?.id, 'handover-yesterday');
    expect(report.lines.single.isConfirmed, isTrue);
    // Today's report does not carry yesterday's receipt.
    final todayReport = await gateway.cashDay('dep-limbe');
    expect(todayReport.lines, isEmpty);
  });

  group('open cash days', () {
    test('lists the earlier days whose cash was never confirmed', () async {
      final today = businessDayOf(DateTime.now());
      final openDay = DateTime(today.year, today.month, today.day - 2);
      final settledDay = DateTime(today.year, today.month, today.day - 1);
      final gateway = MockDistributorGateway(
        ownerDistributorId: 'dep-limbe',
        riders: const [riderB],
        orders: [
          _order(
            id: 'cash-open',
            rider: riderB,
            distributorId: 'dep-limbe',
            createdAt: openDay.add(const Duration(hours: 10)),
            deliveredAt: openDay.add(const Duration(hours: 11)),
          ),
          _order(
            id: 'cash-settled',
            rider: riderB,
            distributorId: 'dep-limbe',
            createdAt: settledDay.add(const Duration(hours: 10)),
            deliveredAt: settledDay.add(const Duration(hours: 11)),
          ),
        ],
        handovers: [
          CashHandover(
            id: 'handover-settled',
            riderId: riderB.id,
            day: settledDay,
            amountFcfa: 8700,
            varianceFcfa: 0,
            dueFcfa: 8700,
          ),
        ],
      );

      final open = await gateway.openCashDays('dep-limbe');

      expect(open.map((day) => day.day), [openDay]);
      expect(open.single.cashDueFcfa, 8700);
      expect(open.single.cashOrders, 1);
      expect(open.single.ridersPending, 1);
    });

    test('an unconfirmed day is opened and leaves the backlog', () async {
      final today = businessDayOf(DateTime.now());
      final openDay = DateTime(today.year, today.month, today.day - 1);
      final gateway = MockDistributorGateway(
        ownerDistributorId: 'dep-limbe',
        riders: const [riderB],
        orders: [
          _order(
            id: 'cash-open',
            rider: riderB,
            distributorId: 'dep-limbe',
            createdAt: openDay.add(const Duration(hours: 10)),
            deliveredAt: openDay.add(const Duration(hours: 11)),
          ),
        ],
        handovers: [
          CashHandover(
            id: 'handover-open',
            riderId: riderB.id,
            day: openDay,
            amountFcfa: 8700,
            varianceFcfa: 0,
            dueFcfa: 8700,
          ),
        ],
      );

      expect(await gateway.openCashDays('dep-limbe'), isEmpty);
    });

    test('the admin backlog spans every depot', () async {
      final today = businessDayOf(DateTime.now());
      final openDay = DateTime(today.year, today.month, today.day - 3);
      final gateway = MockAdminGateway(
        riders: [riderA, riderB],
        orders: [
          _order(
            id: 'cash-a',
            rider: riderA,
            distributorId: 'dep-buea',
            createdAt: openDay.add(const Duration(hours: 9)),
            deliveredAt: openDay.add(const Duration(hours: 10)),
          ),
          _order(
            id: 'cash-b',
            rider: riderB,
            distributorId: 'dep-limbe',
            createdAt: openDay.add(const Duration(hours: 9)),
            deliveredAt: openDay.add(const Duration(hours: 10)),
          ),
        ],
      );
      await gateway.signIn(email: kSuperAdminEmail, password: 'admin1234');

      final open = await gateway.openCashDays();

      expect(open.single.day, openDay);
      expect(open.single.ridersPending, 2);
      expect(open.single.cashDueFcfa, 17400);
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

    testWidgets('names who signed the correction on the rider card', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState(
        riders: MockRiderGateway(profile: riderA),
        demoMode: true,
      );
      final today = businessDayOf(DateTime.now());
      final day = RiderCashDay(
        day: today,
        cashDueFcfa: 8700,
        cashOrders: 1,
        handover: CashHandover(
          id: 'handover-signed',
          riderId: riderA.id,
          day: today,
          amountFcfa: 8000,
          varianceFcfa: -700,
          dueFcfa: 8700,
          adjustments: const [
            CashHandoverAdjustment(
              deltaFcfa: 700,
              reason: 'amount mistyped',
              by: 'Limbe Coastal Gas',
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: CashHandoverCard(day: day)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('cash-handover-corrected')),
        findsOneWidget,
      );
      expect(
        find.textContaining('signed by Limbe Coastal Gas'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('says when the due moved after the handover', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState(
        riders: MockRiderGateway(profile: riderA),
        demoMode: true,
      );
      final today = businessDayOf(DateTime.now());
      final day = RiderCashDay(
        day: today,
        cashDueFcfa: 9800,
        cashOrders: 1,
        handover: CashHandover(
          riderId: riderA.id,
          day: today,
          amountFcfa: 8700,
          varianceFcfa: 0,
          dueFcfa: 8700,
        ),
      );

      await tester.pumpWidget(
        GazScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: CashHandoverCard(day: day)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('cash-due-drift')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
