import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/support_config.dart';
import 'package:gazdirect/data/gas_repository.dart';
import 'package:gazdirect/data/support_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/support_ticket.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/screens/support_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/phone_call.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends MockGasRepository {
  const _Repo(this.orders);

  final List<Order> orders;

  @override
  Future<List<Order>> fetchOrders() async => List.of(orders);
}

/// Records what the screens send while keeping the demo ticket list.
class _Support extends MockSupportGateway {
  _Support({super.tickets});

  final List<SupportTicketDraft> drafts = [];

  @override
  Future<void> submit(SupportTicketDraft draft) async {
    drafts.add(draft);
    await super.submit(draft);
  }
}

Order _order({
  String id = 'live-1',
  OrderStatus status = OrderStatus.confirmed,
  String distributorId = 'depot-a',
  String customerPhone = '671234567',
}) => Order(
  id: id,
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
  status: status,
  createdAt: DateTime(2026, 11, 30, 9),
  customerPhone: customerPhone,
  city: 'Buea',
  distributorId: distributorId,
);

Future<AppState> _state(
  List<Order> orders, {
  _Support? support,
  String customerPhone = '',
}) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState(
    demoMode: true,
    repository: _Repo(orders),
    support: support ?? _Support(),
  );
  if (customerPhone.isNotEmpty) state.setPaymentPhone(customerPhone);
  await state.refreshOrders();
  return state;
}

Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget home, {
  Size size = const Size(420, 1200),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('support navigation', () {
    testWidgets('profile opens the bilingual support screen', (tester) async {
      final state = await _state([]);
      await _pump(tester, state, const Scaffold(body: ProfileScreen()));

      await tester.tap(find.byKey(const ValueKey('profile-support')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('support-screen')), findsOneWidget);
      expect(find.byKey(const ValueKey('support-whatsapp')), findsOneWidget);
      expect(find.byKey(const ValueKey('support-call')), findsOneWidget);
      expect(find.byKey(const ValueKey('support-faq-delayed')), findsOneWidget);
      expect(find.text(state.t.supportHoursValue), findsOneWidget);

      state.setLanguage(AppLanguage.fr);
      await tester.pumpAndSettle();
      expect(find.text('Aide et support'), findsOneWidget);
    });

    testWidgets('checkout opens support from its top bar', (tester) async {
      final state = await _state([]);
      await _pump(tester, state, const CheckoutScreen());

      await tester.tap(find.byKey(const ValueKey('checkout-support')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('support-screen')), findsOneWidget);
    });

    testWidgets('order tracking opens support', (tester) async {
      final state = await _state([_order()]);
      await _pump(
        tester,
        state,
        TrackingScreen(order: state.orders.first),
        size: const Size(420, 900),
      );

      await tester.tap(
        find.byKey(const ValueKey('tracking-support-top')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('support-screen')), findsOneWidget);
    });

    testWidgets('support lists the customer own reports and admins reply', (
      tester,
    ) async {
      final support = _Support(
        tickets: [
          SupportTicket(
            id: 'ticket-a',
            orderId: 'live-1',
            orderCode: 'GD-LIVE1',
            category: SupportCategory.wrongItem,
            notes: 'Delivered a Bocom instead of Tradex.',
            status: SupportTicketStatus.inReview,
            adminNote: 'Depot is arranging the swap.',
            createdAt: DateTime(2026, 11, 30, 10),
          ),
        ],
      );
      final state = await _state([_order()], support: support);
      await _pump(tester, state, const SupportScreen());

      expect(
        find.text('Delivered a Bocom instead of Tradex.'),
        findsOneWidget,
      );
      expect(find.text('In review'), findsOneWidget);
      expect(find.text('Depot is arranging the swap.'), findsOneWidget);
    });
  });

  group('support actions', () {
    testWidgets('WhatsApp and call buttons launch the configured targets', (
      tester,
    ) async {
      final state = await _state([]);
      final links = <Uri>[];
      final calls = <String>[];

      await _pump(
        tester,
        state,
        SupportScreen(
          openWhatsapp: (uri) async {
            links.add(uri);
            return true;
          },
          call: (number) async {
            calls.add(number);
            return PhoneCallResult.noDialler;
          },
        ),
      );

      await tester.tap(find.byKey(const ValueKey('support-whatsapp')));
      await tester.pump();
      expect(links, hasLength(1));
      expect(links.single.host, 'wa.me');
      expect(links.single.path, '/${SupportConfig.whatsappDigits}');
      expect(
        links.single.queryParameters['text'],
        state.t.supportWhatsappMessage,
      );

      await tester.tap(find.byKey(const ValueKey('support-call')));
      await tester.pumpAndSettle();
      expect(calls, [SupportConfig.phoneNumber]);
      // The web cannot prove a call started, so the number is shown instead.
      expect(
        find.text(state.t.supportCallNoDialler(SupportConfig.phoneNumber)),
        findsOneWidget,
      );
    });

    testWidgets('a refused WhatsApp launch is explained', (tester) async {
      final state = await _state([]);
      await _pump(
        tester,
        state,
        SupportScreen(openWhatsapp: (_) async => false),
      );

      await tester.tap(find.byKey(const ValueKey('support-whatsapp')));
      await tester.pumpAndSettle();

      expect(find.text(state.t.supportWhatsappUnavailable), findsOneWidget);
    });
  });

  group('report a problem', () {
    testWidgets('an active order report carries order, depot and contact', (
      tester,
    ) async {
      final support = _Support();
      final state = await _state(
        [_order()],
        support: support,
        customerPhone: '677000111',
      );
      await _pump(
        tester,
        state,
        const Scaffold(body: OrdersScreen()),
        size: const Size(420, 1400),
      );

      await tester.tap(find.byKey(const ValueKey('orders-report-live-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('report-issue-sheet')), findsOneWidget);
      expect(
        find.text(state.t.reportAttachments('GD-LIVE1', '')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('report-category-delayed')));
      await tester.enterText(
        find.byKey(const ValueKey('report-notes')),
        'The rider has not arrived 90 minutes after the ETA.',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('report-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('report-submit')));
      await tester.pumpAndSettle();

      final draft = support.drafts.single;
      expect(draft.orderId, 'live-1');
      expect(draft.orderCode, 'GD-LIVE1');
      expect(draft.distributorId, 'depot-a');
      expect(draft.customerPhone, '677000111');
      expect(draft.category, SupportCategory.delayed);
      expect(draft.notes, contains('90 minutes'));
      expect(find.text(state.t.supportReportSent), findsOneWidget);
    });

    testWidgets('a past delivered order can be reported too', (tester) async {
      final support = _Support();
      final state = await _state([
        _order(id: 'past-1', status: OrderStatus.delivered),
      ], support: support);
      await _pump(
        tester,
        state,
        const Scaffold(body: OrdersScreen()),
        size: const Size(420, 1400),
      );

      await tester.tap(find.byKey(const ValueKey('orders-report-past-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('report-category-refund')));
      await tester.enterText(
        find.byKey(const ValueKey('report-notes')),
        'I was charged twice for this delivery.',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('report-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('report-submit')));
      await tester.pumpAndSettle();

      expect(support.drafts.single.orderId, 'past-1');
      expect(support.drafts.single.category, SupportCategory.refund);
    });

    testWidgets('the sheet refuses a report without a category or words', (
      tester,
    ) async {
      final support = _Support();
      final state = await _state([_order()], support: support);
      await _pump(
        tester,
        state,
        const Scaffold(body: OrdersScreen()),
        size: const Size(420, 1400),
      );

      await tester.tap(find.byKey(const ValueKey('orders-report-live-1')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('report-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('report-submit')));
      await tester.pumpAndSettle();

      expect(find.text(state.t.reportCategoryRequired), findsOneWidget);
      expect(support.drafts, isEmpty);
    });
  });
}
