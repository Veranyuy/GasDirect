import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/auth_service.dart';
import 'package:gazdirect/data/rider_service.dart';
import 'package:gazdirect/data/rider_tracking_service.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/models/payment_status.dart';
import 'package:gazdirect/models/rider.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Rider _rider = Rider(
  id: 'rider-self-1',
  userId: 'account-1',
  name: 'Emeka O.',
  bikePlate: 'SW 123 XZ',
  phone: '+237677445566',
  city: 'Buea',
  vehicleType: 'motorbike',
  approvalStatus: RiderApproval.approved,
  isOnline: true,
);

class _FakeAuth extends AuthGateway {
  @override
  Future<AccountProfile> accountProfile() async => AccountProfile.empty;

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

class _FakeLocationStream implements RiderLocationStream {
  _FakeLocationStream({this.supported = true, this.permission = true});

  final bool supported;
  final bool permission;
  final StreamController<RiderPositionFix> controller =
      StreamController<RiderPositionFix>.broadcast();
  int opened = 0;
  String? locale;

  @override
  bool get isSupported => supported;

  @override
  Future<bool> ensurePermission() async => permission;

  @override
  Stream<RiderPositionFix> positions({required String locale}) {
    opened++;
    this.locale = locale;
    return controller.stream;
  }
}

Order _order({
  String id = '22222222-2222-4222-8222-222222222222',
  OrderStatus status = OrderStatus.confirmed,
  Rider? rider,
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
      paymentStatus: PaymentStatus.pending,
      status: status,
      customerPhone: '677123456',
      city: 'Buea',
      riderId: rider?.id,
      rider: rider,
      createdAt: DateTime(2026, 12, 1, 10, 30),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('tracker', () {
    test('starts the phone stream, throttles fixes and stops', () async {
      final locations = _FakeLocationStream();
      final fixes = <RiderPositionFix>[];
      var now = DateTime(2026, 12, 1, 9);
      final tracker = RiderTracker(
        onPosition: (latitude, longitude) async =>
            fixes.add(RiderPositionFix(latitude: latitude, longitude: longitude)),
        locations: locations,
        clock: () => now,
      );

      expect(await tracker.start(locale: 'fr'), isTrue);
      expect(tracker.isTracking, isTrue);
      expect(locations.opened, 1);
      expect(locations.locale, 'fr');

      locations.controller.add(const RiderPositionFix(latitude: 4.1, longitude: 9.2));
      await Future<void>.delayed(Duration.zero);
      expect(fixes, hasLength(1));

      // Same instant: inside the throttle window, so the fix is not uploaded.
      locations.controller.add(const RiderPositionFix(latitude: 4.11, longitude: 9.21));
      await Future<void>.delayed(Duration.zero);
      expect(fixes, hasLength(1));

      now = now.add(const Duration(seconds: 20));
      locations.controller.add(const RiderPositionFix(latitude: 4.12, longitude: 9.22));
      await Future<void>.delayed(Duration.zero);
      expect(fixes, hasLength(2));
      expect(fixes.last.latitude, 4.12);

      await tracker.stop();
      expect(tracker.isTracking, isFalse);

      locations.controller.add(const RiderPositionFix(latitude: 4.2, longitude: 9.3));
      await Future<void>.delayed(Duration.zero);
      expect(fixes, hasLength(2));
    });

    test('web and desktop builds never start a stream', () async {
      final locations = _FakeLocationStream(supported: false);
      final tracker = RiderTracker(
        onPosition: (latitude, longitude) async {},
        locations: locations,
      );

      expect(await tracker.start(locale: 'en'), isFalse);
      expect(tracker.isTracking, isFalse);
      expect(locations.opened, 0);
    });

    test('a refused permission is a quiet no-op', () async {
      final locations = _FakeLocationStream(permission: false);
      final tracker = RiderTracker(
        onPosition: (latitude, longitude) async {},
        locations: locations,
      );

      expect(await tracker.start(locale: 'en'), isFalse);
      expect(tracker.isTracking, isFalse);
    });

    test('the notification copy is localized', () {
      expect(
        RiderTrackingCopy.forLocale('en').title,
        'GazDirect — Live delivery tracking active',
      );
      expect(
        RiderTrackingCopy.forLocale('fr').title,
        contains('Suivi de livraison'),
      );
    });
  });

  group('app lifecycle', () {
    test('starts on shift with a delivery and stops once delivered', () async {
      final rider = _rider;
      final order = _order(rider: rider);
      final gateway = MockRiderGateway(profile: rider, orders: [order]);
      final locations = _FakeLocationStream();
      final tracker = RiderTracker(
        onPosition: (latitude, longitude) async {},
        locations: locations,
      );
      final state = AppState(
        demoMode: true,
        riders: gateway,
        auth: _FakeAuth(),
        riderTracker: tracker,
      );
      addTearDown(state.dispose);

      await state.signInAccount(
        email: 'emeka@example.com',
        password: 'secret123',
      );
      // Tracking starts in the background so the workspace is never blocked.
      await Future<void>.delayed(Duration.zero);

      expect(state.isLiveTracking, isTrue);
      expect(locations.opened, 1);

      var current = await state.riderAdvance(order);
      expect(current.status, OrderStatus.pickedUp);
      expect(state.isLiveTracking, isTrue, reason: 'still carrying the order');

      current = await state.riderAdvance(current);
      expect(current.status, OrderStatus.enRoute);
      expect(state.isLiveTracking, isTrue);

      current = await state.riderAdvance(current);
      expect(current.status, OrderStatus.delivered);
      expect(state.isLiveTracking, isFalse);
    });

    test('going off shift stops tracking', () async {
      final rider = _rider;
      final gateway = MockRiderGateway(profile: rider, orders: [
        _order(rider: rider),
      ]);
      final locations = _FakeLocationStream();
      final state = AppState(
        demoMode: true,
        riders: gateway,
        auth: _FakeAuth(),
        riderTracker: RiderTracker(
          onPosition: (latitude, longitude) async {},
          locations: locations,
        ),
      );
      addTearDown(state.dispose);

      await state.signInAccount(
        email: 'emeka@example.com',
        password: 'secret123',
      );
      await Future<void>.delayed(Duration.zero);
      expect(state.isLiveTracking, isTrue);

      await state.setRiderOnline(false);
      expect(state.isLiveTracking, isFalse);
    });

    test('a rider with no active delivery is not tracked', () async {
      final rider = _rider;
      final state = AppState(
        demoMode: true,
        riders: MockRiderGateway(
          profile: rider,
          orders: [_order(rider: rider, status: OrderStatus.delivered)],
        ),
        auth: _FakeAuth(),
        riderTracker: RiderTracker(
          onPosition: (latitude, longitude) async {},
          locations: _FakeLocationStream(),
        ),
      );
      addTearDown(state.dispose);

      await state.signInAccount(
        email: 'emeka@example.com',
        password: 'secret123',
      );

      expect(state.isLiveTracking, isFalse);
    });

    test('a browser build stays untracked without throwing', () async {
      final rider = _rider;
      final state = AppState(
        demoMode: true,
        riders: MockRiderGateway(profile: rider, orders: [
          _order(rider: rider),
        ]),
        auth: _FakeAuth(),
        riderTracker: RiderTracker(
          onPosition: (latitude, longitude) async {},
          locations: _FakeLocationStream(supported: false),
        ),
      );
      addTearDown(state.dispose);

      await state.signInAccount(
        email: 'emeka@example.com',
        password: 'secret123',
      );

      expect(state.isLiveTracking, isFalse);
    });
  });
}
