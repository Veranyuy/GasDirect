import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/order_feed.dart';
import 'package:gazdirect/data/payment_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/payment_phone.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestOrderFeed implements OrderFeed {
  final orderController = StreamController<OrderStatusEvent>.broadcast();
  final riderController = StreamController<RiderFix>.broadcast();
  final dispatchController = StreamController<IncomingOrder>.broadcast();

  @override
  Stream<OrderStatusEvent> watchOrder(String orderId) =>
      orderController.stream;

  @override
  Stream<RiderFix> watchRider(String riderId) => riderController.stream;

  @override
  Stream<IncomingOrder> incomingOrders() => dispatchController.stream;

  @override
  Future<void> dispose() async {
    await orderController.close();
    await riderController.close();
    await dispatchController.close();
  }
}

Future<void> _pump(WidgetTester tester, AppState state, Widget screen) async {
  // Tall phone viewport so every checkout field is laid out.
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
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
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

void main() {
  test('mobile money numbers validate per network and normalize +237', () {
    expect(PaymentPhone.normalize('+237 6 71 23 45 67'), '671234567');
    expect(PaymentPhone.normalize('00237 691 23 45 67'), '691234567');

    expect(PaymentPhone.isValid('671234567', PaymentMethod.mtnMomo), isTrue);
    expect(PaymentPhone.isValid('650123456', PaymentMethod.mtnMomo), isTrue);
    expect(PaymentPhone.isValid('684123456', PaymentMethod.mtnMomo), isTrue);
    expect(PaymentPhone.isValid('691234567', PaymentMethod.mtnMomo), isFalse);

    expect(PaymentPhone.isValid('691234567', PaymentMethod.orangeMoney), isTrue);
    expect(PaymentPhone.isValid('659123456', PaymentMethod.orangeMoney), isTrue);
    expect(PaymentPhone.isValid('671234567', PaymentMethod.orangeMoney), isFalse);

    expect(PaymentPhone.isValid('12345', PaymentMethod.mtnMomo), isFalse);
    expect(
      PaymentPhone.isValid('', PaymentMethod.cashOnDelivery),
      isTrue,
    );

    // `cash` is the legacy column value and still maps to cash on delivery.
    expect(PaymentMethod.fromId('cash'), PaymentMethod.cashOnDelivery);
    expect(PaymentMethod.fromId('cash_on_delivery'), PaymentMethod.cashOnDelivery);
    expect(PaymentMethod.fromId('orange_money'), PaymentMethod.orangeMoney);
    expect(PaymentStatus.fromId('paid'), PaymentStatus.paid);
    expect(PaymentStatus.fromId('bogus'), PaymentStatus.pending);
  });

  test('payment labels stay clear in English and French', () {
    const en = GazStrings(AppLanguage.en);
    const fr = GazStrings(AppLanguage.fr);

    expect(en.paymentLabel(PaymentMethod.mtnMomo), 'MTN MoMo');
    expect(en.paymentLabel(PaymentMethod.orangeMoney), 'Orange Money');
    expect(en.paymentLabel(PaymentMethod.cashOnDelivery), 'Cash on Delivery');
    expect(fr.paymentLabel(PaymentMethod.cashOnDelivery), 'Paiement à la livraison');

    expect(
      en.paymentBadge(PaymentStatus.paid, PaymentMethod.mtnMomo),
      'Paid',
    );
    expect(
      fr.paymentBadge(PaymentStatus.paid, PaymentMethod.orangeMoney),
      'Payé',
    );
    expect(
      en.paymentBadge(PaymentStatus.pending, PaymentMethod.cashOnDelivery),
      'Pay on Delivery',
    );
    expect(
      fr.paymentBadge(PaymentStatus.pending, PaymentMethod.cashOnDelivery),
      'Paiement à la livraison',
    );
    expect(
      fr.paymentBadge(PaymentStatus.processing, PaymentMethod.mtnMomo),
      'En cours',
    );

    expect(en.paymentPhoneInvalid(PaymentMethod.mtnMomo), contains('MTN MoMo'));
    expect(
      fr.paymentPhoneInvalid(PaymentMethod.orangeMoney),
      contains('Orange Money'),
    );
  });

  testWidgets('checkout asks for the wallet number, rejects it, then pays',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final payments =
        MockPaymentGateway(settleDelay: const Duration(milliseconds: 900));
    final state = AppState(payments: payments, mobileMoneyEnabled: true);

    await _pump(tester, state, const CheckoutScreen());

    expect(find.text('Mobile Money Number'), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-phone')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('payment-phone')),
      '12345',
    );
    await _orderNow(tester);

    expect(
      find.text('Enter a valid MTN MoMo number (67, 650–654, 680–684).'),
      findsOneWidget,
    );
    expect(state.orders.length, demoOrders.length);

    await tester.enterText(
      find.byKey(const ValueKey('payment-phone')),
      '+237 6 71 23 45 67',
    );
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('Payment'), findsWidgets);
    expect(find.text('Processing payment…'), findsWidgets);
    expect(state.orders.first.paymentStatus, PaymentStatus.processing);
    expect(state.orders.first.customerPhone, '671234567');
    expect(state.orders.first.paymentMethod, PaymentMethod.mtnMomo);

    await tester.pumpAndSettle();

    expect(find.text('Payment confirmed'), findsOneWidget);
    expect(state.orders.first.paymentStatus, PaymentStatus.paid);
    expect(state.orderById(state.orders.first.id)?.paymentStatus,
        PaymentStatus.paid);
  });

  testWidgets('declined sandbox payment shows failed with a retry',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final payments =
        MockPaymentGateway(settleDelay: const Duration(milliseconds: 60));
    final state = AppState(payments: payments, mobileMoneyEnabled: true);

    await _pump(tester, state, const CheckoutScreen());
    await tester.enterText(
      find.byKey(const ValueKey('payment-phone')),
      '671230000',
    );
    await _orderNow(tester);

    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();

    expect(find.text('Payment failed'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(state.orders.first.paymentStatus, PaymentStatus.failed);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(state.orders.first.paymentStatus, PaymentStatus.processing);

    // Let the sandbox timer settle so no timer outlives the test.
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
  });

  testWidgets('cash orders skip mobile money and pay on delivery (FR)',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(language: AppLanguage.fr);
    state.selectPaymentMethod(PaymentMethod.cashOnDelivery);

    await _pump(tester, state, const CheckoutScreen());

    expect(find.text('Paiement à la livraison'), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-phone')), findsNothing);

    await _orderNow(tester);

    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(find.text('Paiement à la livraison'), findsWidgets);
    expect(state.orders.first.paymentMethod, PaymentMethod.cashOnDelivery);
    expect(state.orders.first.paymentStatus, PaymentStatus.pending);
    expect(state.orders.first.customerPhone, '677123456');
  });

  testWidgets('payment_status streams into Orders and Live Tracking',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final feed = TestOrderFeed();
    final state = AppState(feed: feed, mobileMoneyEnabled: true);
    state.setPaymentPhone('671234567');
    await state.placeOrder();
    final order = state.orders.first;

    expect(order.paymentStatus, PaymentStatus.pending);

    await _pump(
      tester,
      state,
      const Scaffold(body: OrdersScreen()),
    );
    expect(find.text('Payment pending'), findsOneWidget);

    feed.orderController.add(
      OrderStatusEvent(
        orderId: order.id,
        status: OrderStatus.enRoute,
        paymentStatus: PaymentStatus.paid,
        rider: demoRider,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Paid'), findsWidgets);
    expect(state.orders.first.paymentStatus, PaymentStatus.paid);

    await _pump(tester, state, TrackingScreen(order: state.orders.first));
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('MTN MoMo · 6 71 23 45 67'), findsOneWidget);

    // Realtime also settles a pending payment in French.
    const fr = GazStrings(AppLanguage.fr);
    expect(fr.paymentBadge(PaymentStatus.paid, PaymentMethod.mtnMomo), 'Payé');

    await feed.dispose();
  });
}
