import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/admin_config.dart';
import 'package:gazdirect/data/admin_service.dart';
import 'package:gazdirect/data/dispatch_service.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/admin/admin_catalogue_tab.dart';
import 'package:gazdirect/screens/admin/admin_orders_tab.dart';
import 'package:gazdirect/screens/admin/admin_riders_tab.dart';
import 'package:gazdirect/screens/admin/admin_sales_tab.dart';
import 'package:gazdirect/screens/admin/admin_team_tab.dart';
import 'package:gazdirect/screens/admin/admin_zones_tab.dart';
import 'package:gazdirect/screens/admin_panel_screen.dart';
import 'package:gazdirect/screens/admin_sign_in_screen.dart';
import 'package:gazdirect/screens/auth_screen.dart';
import 'package:gazdirect/screens/checkout_screen.dart';
import 'package:gazdirect/screens/dispatch_screen.dart';
import 'package:gazdirect/screens/home_screen.dart';
import 'package:gazdirect/screens/main_shell.dart';
import 'package:gazdirect/screens/onboarding_screen.dart';
import 'package:gazdirect/screens/orders_screen.dart';
import 'package:gazdirect/screens/payment_screen.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/screens/rider_application_screen.dart';
import 'package:gazdirect/screens/shop_screen.dart';
import 'package:gazdirect/screens/tracking_screen.dart';
import 'package:gazdirect/screens/usage_survey_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';

/// The narrowest phone the app targets, so a 320 px browser or handset does
/// not clip a card, button row or app bar.
const Size kSmallPhone = Size(320, 568);

const Rider _rider = Rider(
  id: 'rider-app',
  name: 'Emmanuel N.',
  bikePlate: 'SW 451 BH',
  phone: '+237677451821',
  city: 'Buea',
);

Order _order({
  OrderStatus status = OrderStatus.enRoute,
  bool isTracked = true,
  Rider? rider,
  PaymentMethod paymentMethod = PaymentMethod.cashOnDelivery,
  PaymentStatus paymentStatus = PaymentStatus.pending,
}) =>
    Order(
      id: '11111111-1111-4111-8111-111111111111',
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
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      status: status,
      customerPhone: '677123456',
      city: 'Buea',
      riderId: rider?.id,
      rider: rider,
      isTracked: isTracked,
      createdAt: DateTime(2026, 11, 27, 10, 30),
    );

final List<String> _failures = [];

/// Pumps one screen at [size] and fails the test if any frame overflows,
/// including the teardown frame where a late overflow surfaces.
Future<void> _probe(
  WidgetTester tester,
  String name,
  AppState state,
  Widget screen, {
  Size size = kSmallPhone,
  double textScale = 1.0,
  bool needsScaffold = false,
}) async {
  final captured = <FlutterErrorDetails>[];
  final prior = FlutterError.onError;
  FlutterError.onError = captured.add;
  try {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      GazScope(
        state: state,
        child: MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: needsScaffold ? Scaffold(body: screen) : screen,
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  } finally {
    FlutterError.onError = prior;
  }
  for (final detail in captured) {
    _failures.add(
      '$name @ ${size.width.toInt()}x${size.height.toInt()} '
      '×$textScale: ${detail.exceptionAsString().split('\n').first}',
    );
  }
}

void main() {
  testWidgets('customer screens fit a 320px phone', (tester) async {
    final state = AppState(demoMode: true);
    addTearDown(state.dispose);

    await _probe(tester, 'Home', state, const HomeScreen(), needsScaffold: true);
    await _probe(tester, 'Shop', state, const ShopScreen());
    await _probe(tester, 'Orders', state, const OrdersScreen());
    await _probe(tester, 'Profile', state, const ProfileScreen());
    await _probe(tester, 'Checkout', state, const CheckoutScreen());
    await _probe(tester, 'MainShell', state, const MainShell());
    await _probe(tester, 'Auth', state, const AuthScreen());
    await _probe(tester, 'Onboarding', state, const OnboardingScreen());
    await _probe(
      tester,
      'Rider application',
      state,
      const RiderApplicationScreen(),
    );
    await _probe(tester, 'Survey', state, const UsageSurveyScreen());
    await _probe(tester, 'AdminSignIn', state, const AdminSignInScreen());
    await _probe(
      tester,
      'Tracking tracked',
      state,
      TrackingScreen(order: _order(rider: _rider)),
    );
    await _probe(
      tester,
      'Tracking phone',
      state,
      TrackingScreen(order: _order(isTracked: false, rider: _rider)),
    );

    final payments = AppState(demoMode: true, mobileMoneyEnabled: true);
    addTearDown(payments.dispose);
    await _probe(
      tester,
      'Payment',
      payments,
      PaymentScreen(
        order: _order(
          status: OrderStatus.confirmed,
          rider: _rider,
          paymentMethod: PaymentMethod.mtnMomo,
          paymentStatus: PaymentStatus.processing,
        ),
      ),
    );

    final dispatch = MockDispatchGateway(
      orders: [_order(rider: _rider)],
      initialRider: _rider,
    );
    final dispatchState = AppState(dispatch: dispatch, demoMode: true);
    addTearDown(dispatchState.dispose);
    await dispatchState.unlockDispatch('2370');
    await _probe(tester, 'Dispatch', dispatchState, const DispatchScreen());

    final adminState = AppState(admin: MockAdminGateway(), demoMode: true);
    addTearDown(adminState.dispose);
    await adminState.adminSignIn(kSuperAdminEmail, 'admin1234');
    for (final (name, tab) in <(String, Widget)>[
      ('AdminOrders', const AdminOrdersTab()),
      ('AdminRiders', const AdminRidersTab()),
      ('AdminCatalogue', const AdminCatalogueTab()),
      ('AdminZones', const AdminZonesTab()),
      ('AdminSales', const AdminSalesTab()),
      ('AdminTeam', const AdminTeamTab()),
    ]) {
      await _probe(tester, name, adminState, tab, needsScaffold: true);
    }
    await _probe(tester, 'AdminPanel', adminState, const AdminPanelScreen());

    expect(_failures, isEmpty, reason: _failures.join('\n'));
  });

  testWidgets('customer screens survive 1.3x system text at 320px',
      (tester) async {
    final state = AppState(demoMode: true);
    addTearDown(state.dispose);

    await _probe(tester, 'Home', state, const HomeScreen(),
        textScale: 1.3, needsScaffold: true);
    await _probe(tester, 'Shop', state, const ShopScreen(), textScale: 1.3);
    await _probe(tester, 'Orders', state, const OrdersScreen(), textScale: 1.3);
    await _probe(tester, 'Profile', state, const ProfileScreen(),
        textScale: 1.3);
    await _probe(tester, 'Checkout', state, const CheckoutScreen(),
        textScale: 1.3);
    await _probe(tester, 'MainShell', state, const MainShell(), textScale: 1.3);
    await _probe(
      tester,
      'Tracking phone',
      state,
      TrackingScreen(order: _order(isTracked: false, rider: _rider)),
      textScale: 1.3,
    );
    await _probe(tester, 'Dispatch', state, const DispatchScreen(),
        textScale: 1.3);

    expect(_failures, isEmpty, reason: _failures.join('\n'));
  });
}
