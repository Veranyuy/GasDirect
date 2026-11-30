import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/location_service.dart';
import 'package:gazdirect/l10n/gaz_strings.dart';
import 'package:gazdirect/models/location.dart';
import 'package:gazdirect/screens/smart_pin_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/widgets/map_backdrop.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocationService implements LocationService {
  _FakeLocationService(this._next);

  final Future<LocationFix> Function() _next;
  int calls = 0;

  @override
  Future<LocationFix> currentPosition() {
    calls++;
    return _next();
  }
}

/// Pushes the pin screen on top of a placeholder so confirming can pop back.
Future<void> _openPin(
  WidgetTester tester,
  AppState state,
  LocationService service,
) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SmartPinScreen(locationService: service),
                  ),
                ),
                child: const Text('open pin'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open pin'));
  await tester.pumpAndSettle();
}

FilledButton _confirm(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

Future<void> _tapMap(WidgetTester tester, double fx, double fy) async {
  final map = tester.getRect(find.byType(MapBackdrop));
  await tester.tapAt(
    Offset(map.left + map.width * fx, map.top + map.height * fy),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'present location drops the pin in Buea, prices the zone and confirms',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final completer = Completer<LocationFix>();
    final service = _FakeLocationService(() => completer.future);
    final state = AppState();
    await _openPin(tester, state, service);
    expect(state.hasLocationFix, isFalse);

    await tester.tap(find.text('Use Present Location'));
    await tester.pump();

    // Loading state while the fix is pending.
    expect(find.text('Locating…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(
      const LocationFix(latitude: 4.166, longitude: 9.275),
    );
    await tester.pumpAndSettle();

    expect(service.calls, 1);
    // The fix ranks the storefront immediately, before the pin is confirmed.
    expect(state.hasLocationFix, isTrue);
    expect(state.customerLatitude, closeTo(4.166, 0.0001));
    expect(state.customerLongitude, closeTo(9.275, 0.0001));
    // The delivery pin itself still waits for Confirm.
    expect(state.latitude, closeTo(kDefaultLatitude, 0.0001));
    expect(find.text('Locating…'), findsNothing);
    expect(find.text('Great Soppo, Buea'), findsWidgets);
    expect(find.text('1,200 FCFA'), findsOneWidget);
    expect(find.text('Pinned to your present location'), findsOneWidget);
    expect(_confirm(tester, 'Confirm Location').onPressed, isNotNull);

    await tester.tap(find.text('Confirm Location'));
    await tester.pumpAndSettle();

    expect(find.byType(SmartPinScreen), findsNothing);
    expect(state.zoneName, 'Great Soppo, Buea');
    expect(state.latitude, closeTo(4.166, 0.0001));
    expect(state.longitude, closeTo(9.275, 0.0001));
    expect(state.selectedZone.feeFcfa, 1200);
  });

  testWidgets('present location in Limbe matches the Limbe zone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.setCity('Limbe');
    await _openPin(
      tester,
      state,
      _FakeLocationService(
        () async => const LocationFix(latitude: 4.0230, longitude: 9.2078),
      ),
    );

    await tester.tap(find.text('Use Present Location'));
    await tester.pumpAndSettle();

    expect(find.text('Mile 4, Limbe'), findsWidgets);
    expect(find.text('2,500 FCFA'), findsOneWidget);
    expect(find.text('Pinned to your present location'), findsOneWidget);
    expect(_confirm(tester, 'Confirm Location').onPressed, isNotNull);
  });

  testWidgets('GPS outside a priced area trips the guardrail and blocks Confirm',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await _openPin(
      tester,
      state,
      _FakeLocationService(
        // Douala: outside the radius of every Buea zone.
        () async => const LocationFix(latitude: 4.0511, longitude: 9.7679),
      ),
    );

    await tester.tap(find.text('Use Present Location'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Your position is not in a priced delivery area — drop the pin on your '
        'neighbourhood.',
      ),
      findsOneWidget,
    );
    expect(_confirm(tester, 'Confirm Location').onPressed, isNull);

    // The failed GPS fix must not block a manual Buea pin.
    final map = tester.getRect(find.byType(MapBackdrop));
    await tester.tapAt(
      Offset(map.left + map.width * 0.32, map.top + map.height * 0.78),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Buea'), findsWidgets);
    expect(
      find.text(
        'Your position is not in a priced delivery area — drop the pin on your '
        'neighbourhood.',
      ),
      findsNothing,
    );
    expect(_confirm(tester, 'Confirm Location').onPressed, isNotNull);
  });

  testWidgets('every GPS failure shows its own message and keeps manual pinning',
      (tester) async {
    final cases = <LocationFailure, String>{
      LocationFailure.servicesDisabled:
          'Turn on location services to use your present location.',
      LocationFailure.permissionDenied:
          'Location permission is needed. Allow it, or place the pin manually.',
      LocationFailure.permissionDeniedForever:
          'Location is blocked for GazDirect. Enable it in settings, or place the pin manually.',
      LocationFailure.timeout:
          'Could not get a GPS fix in time. Place the pin manually.',
      LocationFailure.unavailable:
          'Your location is unavailable right now. Place the pin manually.',
    };

    for (final entry in cases.entries) {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      final service = _FakeLocationService(
        () async => throw LocationException(entry.key),
      );
      await _openPin(tester, state, service);

      await tester.tap(find.text('Use Present Location'));
      await tester.pumpAndSettle();

      expect(find.text(entry.value), findsOneWidget, reason: entry.key.name);
      expect(find.text('Locating…'), findsNothing);
      expect(find.text('Use Present Location'), findsOneWidget);
      // The default Molyko pin is still valid and confirmable.
      expect(_confirm(tester, 'Confirm Location').onPressed, isNotNull);

      // Manual selection keeps working after the failure.
      await _tapMap(tester, 0.32, 0.78);
      expect(find.textContaining('Buea'), findsWidgets);
      expect(_confirm(tester, 'Confirm Location').onPressed, isNotNull);
    }
  });

  testWidgets('present-location copy and failures are translated in French',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(language: AppLanguage.fr);
    await _openPin(
      tester,
      state,
      _FakeLocationService(
        () async => throw const LocationException(
          LocationFailure.permissionDenied,
        ),
      ),
    );

    expect(find.text('Utiliser ma position'), findsOneWidget);
    expect(
      _confirm(tester, 'Confirmer la position').onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Utiliser ma position'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'L’autorisation de localisation est nécessaire. Autorisez-la ou '
        'placez le repère manuellement.',
      ),
      findsOneWidget,
    );
    expect(find.text('Localisation…'), findsNothing);
    expect(find.text('Utiliser ma position'), findsOneWidget);
  });
}
