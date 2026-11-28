import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/config/admin_config.dart';
import 'package:gazdirect/data/admin_service.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/rider_service.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/screens/admin/admin_riders_tab.dart';
import 'package:gazdirect/screens/profile_screen.dart';
import 'package:gazdirect/screens/rider_application_screen.dart';
import 'package:gazdirect/screens/rider_workspace_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Approved smartphone rider linked to an account.
const Rider approvedRider = Rider(
  id: 'rider-self-1',
  userId: 'account-1',
  name: 'Emeka O.',
  bikePlate: 'SW 123 XZ',
  phone: '+237677445566',
  city: 'Buea',
  vehicleType: 'motorbike',
  approvalStatus: RiderApproval.approved,
);

const Rider pendingRider = Rider(
  id: 'rider-self-2',
  userId: 'account-2',
  name: 'Ibrahim S.',
  bikePlate: 'SW 100 AA',
  phone: '+237677001122',
  city: 'Buea',
  idNumber: 'CM-9911',
  approvalStatus: RiderApproval.pending,
  isOnline: false,
);

class _FakeAuth implements AuthGateway {
  _FakeAuth({this.profile = AccountProfile.empty});

  /// What the account already has on file, as sign-up metadata would hold it.
  final AccountProfile profile;

  @override
  Future<AccountProfile> accountProfile() async => profile;

  @override
  Future<void> savePreferredCity(String city) async {}

  @override
  Future<AuthAccount> signIn({
    required String email,
    required String password,
  }) async =>
      AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<AuthAccount> signUp({
    required String name,
    required String phone,
    required String email,
    required String password,
  }) async =>
      AuthAccount(email: email.trim().toLowerCase());

  @override
  Future<void> signOut() async {}
}

Order _order({
  String id = '22222222-2222-4222-8222-222222222222',
  OrderStatus status = OrderStatus.confirmed,
  Rider? rider,
  String city = 'Buea',
}) =>
    Order(
      id: id,
      productId: 'tradex-12-5',
      brand: 'Tradex',
      sizeKg: 12.5,
      quantity: 1,
      unitPriceFcfa: 7900,
      deliveryFeeFcfa: 800,
      zoneName: city == 'Limbe' ? 'Mile 4 Zone' : 'Molyko Zone',
      landmark: "Bong's Hostel, 2nd floor, black gate",
      latitude: 4.148,
      longitude: 9.293,
      paymentMethod: PaymentMethod.cashOnDelivery,
      paymentStatus: PaymentStatus.pending,
      status: status,
      customerPhone: '677123456',
      customerName: 'Nadege E.',
      city: city,
      riderId: rider?.id,
      rider: rider,
      createdAt: DateTime(2026, 11, 28, 9, 15),
    );

Future<void> _pump(
  WidgetTester tester,
  AppState state,
  Widget screen, {
  Size size = const Size(420, 1800),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // Session mode and the saved profile live in SharedPreferences.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a guest is asked to sign in before applying to ride',
      (tester) async {
    final state = AppState(demoMode: true, riders: MockRiderGateway());
    addTearDown(state.dispose);

    await _pump(tester, state, const Scaffold(body: ProfileScreen()));

    expect(find.text('Become a Dispatch Rider'), findsOneWidget);
    expect(
      find.text(
        'Create an account or sign in to apply — rider applications are tied '
        'to your GazDirect login.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('rider-sign-in')), findsOneWidget);
    // The form is only for signed-in accounts.
    expect(find.byKey(const ValueKey('rider-apply')), findsNothing);
  });

  testWidgets('a signed-in customer applies and waits for admin review',
      (tester) async {
    final riders = MockRiderGateway();
    final state = AppState(
      demoMode: true,
      riders: riders,
      auth: _FakeAuth(),
    );
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'ibrahim@example.com',
      password: 'secret123',
    );
    expect(state.myRider, isNull);

    await _pump(tester, state, const Scaffold(body: ProfileScreen()));
    await tester.tap(find.byKey(const ValueKey('rider-apply')));
    await tester.pumpAndSettle();
    expect(find.byType(RiderApplicationScreen), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('rider-apply-name')),
      'Ibrahim S.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('rider-apply-phone')),
      '677 00 11 22',
    );
    await tester.enterText(
      find.byKey(const ValueKey('rider-apply-plate')),
      'sw 100 aa',
    );
    await tester.enterText(
      find.byKey(const ValueKey('rider-apply-id')),
      'CM-9911',
    );
    await tester.tap(find.byKey(const ValueKey('rider-apply-phone-only')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rider-apply-submit')));
    await tester.pumpAndSettle();

    final rider = state.myRider;
    expect(rider, isNotNull);
    expect(rider!.approvalStatus, RiderApproval.pending);
    expect(rider.usesApp, isFalse);
    expect(rider.city, 'Buea');
    expect(rider.plateNumber, 'SW 100 AA');

    // Back on Profile, the verdict replaces the form.
    expect(find.text('Pending admin review'), findsOneWidget);
    expect(find.byKey(const ValueKey('rider-open-workspace')), findsNothing);
  });

  testWidgets('the form starts from the name and phone the account has on file',
      (tester) async {
    final state = AppState(
      demoMode: true,
      riders: MockRiderGateway(),
      auth: _FakeAuth(
        profile: const AccountProfile(
          name: 'Ama N.',
          phone: '+237 677 12 34 56',
        ),
      ),
    );
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'ama@example.com',
      password: 'secret123',
    );

    await _pump(tester, state, const Scaffold(body: ProfileScreen()));
    await tester.tap(find.byKey(const ValueKey('rider-apply')));
    await tester.pumpAndSettle();

    final name = tester.widget<TextField>(
      find.byKey(const ValueKey('rider-apply-name')),
    );
    final phone = tester.widget<TextField>(
      find.byKey(const ValueKey('rider-apply-phone')),
    );
    expect(name.controller!.text, 'Ama N.');
    expect(phone.controller!.text, '6 77 12 34 56');
  });

  testWidgets('an approved rider is offered the workspace from Profile',
      (tester) async {
    final state = AppState(
      demoMode: true,
      riders: MockRiderGateway(profile: approvedRider),
      auth: _FakeAuth(),
    );
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'emeka@example.com',
      password: 'secret123',
    );

    await _pump(tester, state, const Scaffold(body: ProfileScreen()));

    expect(find.text('Approved'), findsOneWidget);
    expect(find.byKey(const ValueKey('rider-open-workspace')), findsOneWidget);
    expect(find.byKey(const ValueKey('rider-apply')), findsNothing);
  });

  testWidgets('an approved phone-only rider gets the roster card, no workspace',
      (tester) async {
    const phoneOnlyRider = Rider(
      id: 'rider-self-3',
      userId: 'account-3',
      name: 'Paul T.',
      bikePlate: 'SW 882 CD',
      phone: '+237699112233',
      city: 'Buea',
      usesApp: false,
      approvalStatus: RiderApproval.approved,
      isOnline: true,
    );
    final state = AppState(
      demoMode: true,
      riders: MockRiderGateway(profile: phoneOnlyRider),
      auth: _FakeAuth(),
    );
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'paul@example.com',
      password: 'secret123',
    );

    await _pump(tester, state, const Scaffold(body: ProfileScreen()));

    // Approved, but dispatched by phone: the card says where jobs arrive and
    // offers nothing to open.
    expect(find.text('Approved'), findsOneWidget);
    expect(
      find.text(
        'You are on the roster. Dispatch will call you with each delivery — '
        'no app updates needed.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Phone-call only'), findsWidgets);
    expect(find.byKey(const ValueKey('rider-open-workspace')), findsNothing);
    expect(find.byKey(const ValueKey('rider-apply')), findsNothing);
  });

  test('an approved phone-only rider has no jobs in the app', () async {
    const phoneOnlyRider = Rider(
      id: 'rider-self-4',
      userId: 'account-4',
      name: 'Paul T.',
      bikePlate: 'SW 882 CD',
      phone: '+237699112233',
      city: 'Buea',
      usesApp: false,
      approvalStatus: RiderApproval.approved,
    );
    final gateway = MockRiderGateway(
      profile: phoneOnlyRider,
      orders: [_order(rider: phoneOnlyRider)],
    );

    // Mirrors `rider_jobs()` and the `rider advances own delivery` policy, which
    // both require `uses_app`: dispatch owns the status, not the rider.
    await expectLater(
      gateway.jobs(),
      throwsA(
        isA<RiderException>().having(
          (error) => error.failure,
          'failure',
          RiderFailure.notApproved,
        ),
      ),
    );
  });

  testWidgets('an admin approves a pending application in the Riders tab',
      (tester) async {
    final admin = MockAdminGateway();
    await admin.signIn(email: kSuperAdminEmail, password: 'admin1234');
    final application = await admin.saveRider(
      name: pendingRider.name,
      phone: pendingRider.phone,
      plate: pendingRider.bikePlate,
      city: pendingRider.city,
      idNumber: pendingRider.idNumber,
      usesApp: true,
      approvalStatus: RiderApproval.pending,
    );

    final state = AppState(admin: admin, demoMode: true);
    addTearDown(state.dispose);
    await _pump(tester, state, const Scaffold(body: AdminRidersTab()));

    expect(find.text('Pending applications'), findsOneWidget);
    expect(find.text(pendingRider.name), findsOneWidget);
    expect(find.text('CM-9911'), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('admin-approve-${application.id}')),
    );
    await tester.pumpAndSettle();

    final roster = await admin.fetchRiders();
    final approved =
        roster.firstWhere((rider) => rider.id == application.id);
    expect(approved.approvalStatus, RiderApproval.approved);
    expect(find.text('Ibrahim S.'), findsWidgets);
  });

  test('an admin adds a phone-call rider who is dispatched without GPS',
      () async {
    final admin = MockAdminGateway(orders: [_order(city: 'Limbe')]);
    await admin.signIn(email: kSuperAdminEmail, password: 'admin1234');

    final rider = await admin.saveRider(
      name: 'Paul T.',
      phone: '+237699112233',
      plate: 'SW 882 CD',
      city: 'Limbe',
      usesApp: false,
      approvalStatus: RiderApproval.approved,
      isOnline: true,
    );
    expect(rider.approvalStatus, RiderApproval.approved);
    expect(rider.usesApp, isFalse);

    final order = _order(city: 'Limbe');
    var updated = await admin.assignRider(order, rider);
    expect(updated.isTracked, isFalse);
    expect(updated.rider?.phone, '+237699112233');

    // The admin walks the phone delivery to "order sent" one step at a time.
    updated = await admin.advanceOrder(updated);
    expect(updated.status, OrderStatus.pickedUp);
    updated = await admin.advanceOrder(updated);
    expect(updated.status, OrderStatus.enRoute);
    expect(updated.isTracked, isFalse);
  });

  test('an approved app rider walks a cash job to delivered', () async {
    final order = _order(rider: approvedRider);
    final gateway = MockRiderGateway(
      profile: approvedRider,
      orders: [order],
      summary: const DailyCod(deliveries: 1, cashFcfa: 8700),
    );
    final state = AppState(riders: gateway, demoMode: true);
    addTearDown(state.dispose);

    final jobs = await state.riderJobs();
    expect(jobs, hasLength(1));

    var step = await state.riderAdvance(jobs.first);
    expect(step.status, OrderStatus.pickedUp);

    step = await state.riderAdvance(step);
    expect(step.status, OrderStatus.enRoute);
    expect(step.paymentStatus, PaymentStatus.pending);

    step = await state.riderAdvance(step);
    expect(step.status, OrderStatus.delivered);
    expect(step.paymentStatus, PaymentStatus.paid);

    expect(await state.riderJobs(), isEmpty);
    expect((await state.riderDailyCod()).cashFcfa, 8700);
  });

  test('a pending rider has no jobs until an admin approves', () async {
    final gateway = MockRiderGateway(
      profile: pendingRider,
      orders: [_order(rider: pendingRider)],
    );

    await expectLater(
      gateway.jobs(),
      throwsA(
        isA<RiderException>().having(
          (error) => error.failure,
          'failure',
          RiderFailure.notApproved,
        ),
      ),
    );
  });

  test('an account can apply only once', () async {
    final gateway = MockRiderGateway();
    const application = RiderApplication(
      fullName: 'Emeka O.',
      phone: '677445566',
      city: 'Buea',
      vehicleType: 'motorbike',
      plateNumber: 'SW 123 XZ',
      idNumber: 'CM-1234',
      usesApp: true,
    );

    final rider = await gateway.apply(application);
    expect(rider.approvalStatus, RiderApproval.pending);

    await expectLater(
      gateway.apply(application),
      throwsA(
        isA<RiderException>().having(
          (error) => error.failure,
          'failure',
          RiderFailure.alreadyRegistered,
        ),
      ),
    );
  });

  testWidgets('the rider workspace shows the job, cash and next step',
      (tester) async {
    final order = _order(status: OrderStatus.pickedUp, rider: approvedRider);
    final gateway = MockRiderGateway(
      profile: approvedRider,
      orders: [order],
      summary: const DailyCod(deliveries: 2, cashFcfa: 15000),
    );
    final state = AppState(
      demoMode: true,
      riders: gateway,
      auth: _FakeAuth(),
    );
    addTearDown(state.dispose);
    await state.signInAccount(
      email: 'emeka@example.com',
      password: 'secret123',
    );

    await _pump(tester, state, const RiderWorkspaceScreen());

    expect(find.text('Active jobs'), findsOneWidget);
    expect(find.text('Emeka O.'), findsOneWidget);
    expect(find.text('Nadege E.'), findsOneWidget);
    expect(find.text(fcfa(15000)), findsOneWidget);
    expect(find.text(fcfa(8700)), findsOneWidget);
    expect(find.text('Start Delivery (En Route)'), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('rider-workspace-step-${order.id}')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Complete Delivery & Cash Collected'), findsOneWidget);
    expect(find.text('En route'), findsWidgets);
  });
}
