import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/location_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/l10n/market_strings.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/distributor.dart';
import 'package:gazdirect/models/location.dart';
import 'package:gazdirect/screens/distributor_application_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/pinned_address.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Molyko, Buea: a fix the demo zones know.
const LocationFix _molykoFix = LocationFix(latitude: 4.1480, longitude: 9.2930);

class _FixedLocation implements LocationService {
  const _FixedLocation(this.fix);

  final LocationFix fix;

  @override
  Future<LocationFix> currentPosition() async => fix;
}

class _DeniedLocation implements LocationService {
  const _DeniedLocation();

  @override
  Future<LocationFix> currentPosition() async =>
      throw const LocationException(LocationFailure.permissionDenied);
}

Future<void> _pump(WidgetTester tester, AppState state, Widget screen) async {
  // Tall enough that the lazily built list holds the whole form, pinned
  // preview included, so every field can be read and typed into.
  await tester.binding.setSurfaceSize(const Size(390, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

/// A marketplace with no depot yet, so the account is about to apply. The
/// marketplace is deliberately not loaded, so the demo zones stay readable.
AppState _applyingState() {
  final market = MockDistributorGateway(
    distributors: const [],
    products: const [],
    shopItems: const [],
    zones: const [],
    ownerDistributorId: null,
  );
  return AppState(market: market, demoMode: true);
}

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('wizard-next')));
  await tester.pumpAndSettle();
}

/// Ticks Tradex 12.5 kg and prices its refill, which the cylinder step needs
/// before it may continue.
Future<void> _pickCylinder(WidgetTester tester) async {
  final cylinder = find.byKey(const ValueKey('cyl-tradex-12-5'));
  await tester.ensureVisible(cylinder);
  await tester.pumpAndSettle();
  await tester.tap(cylinder);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('cyl-refill-tradex-12-5')),
    '7900',
  );
}

/// Everything the wizard requires: the profile, one priced cylinder and one
/// delivery zone, so the registration is complete and ready to sell.
Future<void> _fillRequiredFields(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('distributor-business')),
    'Molyko Gas Hub',
  );
  await tester.enterText(
    find.byKey(const ValueKey('distributor-phone')),
    '677451823',
  );
  await _next(tester);
  await _pickCylinder(tester);
  await _next(tester);
  // The equipment step is optional.
  await _next(tester);
  await tester.enterText(
    find.byKey(const ValueKey('zone-neighborhood-0')),
    'Molyko',
  );
  await tester.enterText(find.byKey(const ValueKey('zone-fee-0')), '800');
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('submit-distributor')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('pin inference', () {
    test('the typed city is kept when the fix is near it', () {
      // A fix on Tiko's centre is still read as Buea, the city already chosen,
      // so a depot on a town border is never renamed under the owner.
      expect(cityForPin(4.0750, 9.3600, preferred: 'Buea'), 'Buea');
    });

    test('a fix in another region names the nearest shortlisted town', () {
      expect(cityForPin(4.1480, 9.2930, preferred: 'Douala'), 'Buea');
      expect(cityForPin(3.8700, 11.5200, preferred: ''), 'Yaoundé');
    });

    test('a fix far from every town leaves the city alone', () {
      expect(cityForPin(0.0, 0.0, preferred: 'Douala'), isNull);
    });

    test('the nearest published neighbourhood names the area', () {
      expect(neighborhoodForPin(demoZones, 4.1480, 9.2930), 'Molyko');
      expect(neighborhoodForPin(demoZones, 4.0180, 9.1990), 'Newtown');
      // Ngaoundéré is nowhere near the launch zones.
      expect(neighborhoodForPin(demoZones, 7.3167, 13.5833), isNull);
    });

    test('the pinned address combines the town and the area', () {
      final pinned = pinnedAddressFor(
        latitude: 4.1480,
        longitude: 9.2930,
        preferredCity: 'Douala',
        zones: demoZones,
      );
      expect(pinned.city, 'Buea');
      expect(pinned.neighborhood, 'Molyko');
    });
  });

  group('distributor registration', () {
    testWidgets('pins the live location and saves it, without a tax ID', (
      tester,
    ) async {
      final state = _applyingState();
      await _pump(
        tester,
        state,
        const DistributorApplicationScreen(
          initialCity: 'Douala',
          locationService: _FixedLocation(_molykoFix),
        ),
      );

      expect(
        find.byKey(const ValueKey('distributor-location-pinned')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('distributor-use-location')));
      await tester.pumpAndSettle();

      // The coordinate badge and map preview confirm what will be saved.
      expect(
        find.byKey(const ValueKey('distributor-location-pinned')),
        findsOneWidget,
      );
      expect(find.text('Location pinned • 4.1480, 9.2930'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('distributor-location-map')),
        findsOneWidget,
      );

      // The fix names the town and the neighbourhood, and both stay editable.
      expect(find.text('Buea'), findsOneWidget);
      expect(_fieldText(tester, 'distributor-neighborhood'), 'Molyko');

      expect(_fieldText(tester, 'distributor-registration'), isEmpty);
      await _fillRequiredFields(tester);
      await _submit(tester);

      final depot = state.myDistributor!;
      expect(depot.city, 'Buea');
      expect(depot.neighborhood, 'Molyko');
      expect(depot.latitude, closeTo(4.1480, 0.0001));
      expect(depot.longitude, closeTo(9.2930, 0.0001));
      // No NIU / RCCM typed: the application still lands, with no tax ID.
      expect(depot.registrationNumber, isNull);
      // The storefront configured on the wizard lands with the application.
      expect(depot.approvalStatus, DistributorApproval.pending);
      expect(depot.brandsCarried, contains('Tradex'));
    });

    testWidgets('typed text and a provided tax ID survive the pin', (
      tester,
    ) async {
      final state = _applyingState();
      await _pump(
        tester,
        state,
        const DistributorApplicationScreen(
          initialCity: 'Buea',
          locationService: _FixedLocation(_molykoFix),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('distributor-neighborhood')),
        'Molyko, near the market',
      );
      await tester.enterText(
        find.byKey(const ValueKey('distributor-registration')),
        'NIU-2026-114',
      );
      await tester.tap(find.byKey(const ValueKey('distributor-use-location')));
      await tester.pumpAndSettle();

      // The neighbourhood the owner typed is not overwritten by the fix.
      expect(
        _fieldText(tester, 'distributor-neighborhood'),
        'Molyko, near the market',
      );

      await _fillRequiredFields(tester);
      await _submit(tester);

      expect(state.myDistributor!.registrationNumber, 'NIU-2026-114');
      expect(state.myDistributor!.latitude, closeTo(4.1480, 0.0001));
    });

    testWidgets('a refused GPS fix explains itself and keeps the form usable', (
      tester,
    ) async {
      final state = _applyingState();
      await _pump(
        tester,
        state,
        const DistributorApplicationScreen(
          initialCity: 'Buea',
          locationService: _DeniedLocation(),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('distributor-use-location')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('distributor-location-error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('distributor-location-pinned')),
        findsNothing,
      );

      // Typing the address by hand still submits, with no pin saved.
      await tester.enterText(
        find.byKey(const ValueKey('distributor-neighborhood')),
        'Molyko',
      );
      await _fillRequiredFields(tester);
      await _submit(tester);

      expect(state.myDistributor, isNotNull);
      expect(state.myDistributor!.latitude, isNull);
      expect(state.myDistributor!.longitude, isNull);
    });

    test('the tax ID is labelled optional in both languages', () {
      final en = MarketStrings(AppLanguage.en).registrationNumber;
      final fr = MarketStrings(AppLanguage.fr).registrationNumber;
      expect(en.toLowerCase(), contains('optional'));
      expect(fr.toLowerCase(), contains('facultatif'));
    });
  });
}
