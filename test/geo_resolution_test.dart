import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/distributor_service.dart';
import 'package:gazdirect/data/location_service.dart';
import 'package:gazdirect/data/reverse_geocoder.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/location.dart';
import 'package:gazdirect/screens/distributor_application_screen.dart';
import 'package:gazdirect/screens/smart_pin_screen.dart';
import 'package:gazdirect/state/app_state.dart';
import 'package:gazdirect/theme/app_theme.dart';
import 'package:gazdirect/utils/pinned_address.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Down Beach, Limbe: the fix the GPS actually reports.
const LocationFix _limbeFix = LocationFix(latitude: 4.0186, longitude: 9.2043);

class _FixedLocation implements LocationService {
  const _FixedLocation(this.fix);

  final LocationFix fix;

  @override
  Future<LocationFix> currentPosition() async => fix;
}

class _FakeGeocoder implements ReverseGeocoder {
  _FakeGeocoder(this.place);

  final GeocodedPlace? place;
  int calls = 0;

  @override
  Future<GeocodedPlace?> lookup(double latitude, double longitude) async {
    calls++;
    return place;
  }
}

Map<String, dynamic> _nominatimBody() => {
  'display_name': 'Down Beach, Limbe, Fako, South-West, Cameroon',
  'address': {
    'suburb': 'Down Beach',
    'town': 'Limbe',
    'county': 'Fako',
    'state': 'South-West',
    'country': 'Cameroon',
  },
};

Future<void> _pumpRegistration(
  WidgetTester tester,
  AppState state,
  ReverseGeocoder geocoder,
) async {
  await tester.binding.setSurfaceSize(const Size(390, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: DistributorApplicationScreen(
          initialCity: 'Buea',
          locationService: const _FixedLocation(_limbeFix),
          reverseGeocoder: geocoder,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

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

Future<void> _openPin(
  WidgetTester tester,
  AppState state,
  ReverseGeocoder geocoder,
) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    GazScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: SmartPinScreen(
          locationService: const _FixedLocation(_limbeFix),
          reverseGeocoder: geocoder,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Nominatim reverse geocoding', () {
    test('reads the town, neighbourhood and street', () {
      final place = placeFromNominatim(_nominatimBody())!;
      expect(place.city, 'Limbe');
      expect(place.neighborhood, 'Down Beach');
      expect(place.street, isNull);
    });

    test('falls back through village, quarter and road', () {
      final place = placeFromNominatim({
        'address': {
          'village': 'Bakingili',
          'quarter': 'Mile 4',
          'road': 'Mile 4 Road',
        },
      })!;
      expect(place.city, 'Bakingili');
      expect(place.neighborhood, 'Mile 4');
      expect(place.street, 'Mile 4 Road');
    });

    test('a bare display name still names the street', () {
      final place = placeFromNominatim({
        'display_name': 'Bota Road, Limbe, Cameroon',
      })!;
      expect(place.street, 'Bota Road');
      expect(place.city, isNull);
    });

    test('an answer with no address block is not a place', () {
      expect(placeFromNominatim({'address': <String, dynamic>{}}), isNull);
      expect(placeFromNominatim(const {}), isNull);
    });

    test('an HTTP answer becomes a place', () async {
      final geocoder = NominatimReverseGeocoder(
        client: MockClient((request) async {
          // The exact device fix is what is asked about, not a city centre.
          expect(request.url.queryParameters['lat'], '4.018600');
          expect(request.url.queryParameters['lon'], '9.204300');
          return http.Response(
            jsonEncode(_nominatimBody()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final place = await geocoder.lookup(4.0186, 9.2043);
      expect(place?.city, 'Limbe');
      expect(place?.neighborhood, 'Down Beach');
    });

    test('a failed or broken answer is null, never a guessed city', () async {
      for (final response in [
        http.Response('down', 503),
        http.Response('not json', 200),
        http.Response('{"address": "Limbe"}', 200),
      ]) {
        final geocoder = NominatimReverseGeocoder(
          client: MockClient((request) async => response),
        );
        expect(await geocoder.lookup(4.0186, 9.2043), isNull);
      }
    });
  });

  group('Cameroonian place resolution', () {
    test('Limbe coordinates resolve to Limbe, never Yaoundé', () {
      final city = cityForPin(4.0186, 9.2043);
      expect(city, 'Limbe');
      expect(city, isNot('Yaoundé'));
      // The capital far away is not the fallback for every unknown pin.
      expect(cityForPin(4.0186, 9.2043, preferred: ''), 'Limbe');
    });

    test('accented geocoder spellings match the app town list', () {
      expect(canonicalCityName('Limbé'), 'Limbe');
      expect(canonicalCityName('yaounde'), 'Yaoundé');
      expect(canonicalCityName('Bamenda'), 'Bamenda');
      expect(canonicalCityName('  '), isNull);
    });

    test('the geocoded neighbourhood beats the published zone name', () {
      final address = resolvedAddressFor(
        latitude: 4.0186,
        longitude: 9.2043,
        zones: demoZones,
        place: const GeocodedPlace(city: 'Limbé', neighborhood: 'Down Beach'),
      );
      expect(address.city, 'Limbe');
      expect(address.neighborhood, 'Down Beach');
    });

    test('without a lookup the zone neighbourhood still names the pin', () {
      final address = resolvedAddressFor(
        latitude: 4.0186,
        longitude: 9.2043,
        zones: demoZones,
      );
      expect(address.city, 'Limbe');
      expect(address.neighborhood, isNotNull);
      expect(address.neighborhood, isNot('Yaoundé'));
    });
  });

  group('distributor registration pin', () {
    testWidgets('keeps the exact Limbe fix and names it Down Beach', (
      tester,
    ) async {
      final state = _applyingState();
      final geocoder = _FakeGeocoder(
        const GeocodedPlace(city: 'Limbé', neighborhood: 'Down Beach'),
      );
      await _pumpRegistration(tester, state, geocoder);

      await tester.tap(find.byKey(const ValueKey('distributor-use-location')));
      await tester.pumpAndSettle();

      expect(geocoder.calls, 1);
      // The coordinates are the device's, printed to four decimals.
      expect(
        find.text('Location pinned • 4.0186, 9.2043'),
        findsOneWidget,
      );
      expect(find.text('Limbe'), findsOneWidget);
      expect(_fieldText(tester, 'distributor-neighborhood'), 'Down Beach');
    });

    testWidgets('a failed lookup keeps the coordinates and the nearest town', (
      tester,
    ) async {
      final state = _applyingState();
      await _pumpRegistration(tester, state, _FakeGeocoder(null));

      await tester.tap(find.byKey(const ValueKey('distributor-use-location')));
      await tester.pumpAndSettle();

      expect(find.text('Location pinned • 4.0186, 9.2043'), findsOneWidget);
      // The nearest town names it even though the form opened on Buea.
      expect(find.text('Limbe'), findsOneWidget);
      expect(_fieldText(tester, 'distributor-neighborhood'), isNotEmpty);
    });
  });

  group('checkout pin', () {
    testWidgets('shows the exact fix and its real neighbourhood', (
      tester,
    ) async {
      final state = AppState();
      await state.setCity('Limbe');
      await _openPin(
        tester,
        state,
        _FakeGeocoder(
          const GeocodedPlace(city: 'Limbé', neighborhood: 'Down Beach'),
        ),
      );

      await tester.tap(find.text('Use Present Location'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('4.0186, 9.2043'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('pin-place-label')),
        findsOneWidget,
      );
      expect(find.text('Down Beach, Limbe'), findsOneWidget);
      expect(state.customerLatitude, closeTo(4.0186, 0.00001));
      expect(state.customerLongitude, closeTo(9.2043, 0.00001));
    });
  });
}
