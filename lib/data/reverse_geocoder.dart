import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// What a coordinate is called on the ground.
///
/// Any field may be missing: a rural fix has no neighbourhood, and a failed
/// lookup returns null rather than a guessed town, so the caller can fall back
/// to its own nearest-city match instead of inventing an address.
class GeocodedPlace {
  const GeocodedPlace({this.city, this.neighborhood, this.street});

  /// Town or city name as the geocoder spells it, e.g. `Limbe` or `Limbé`.
  final String? city;

  /// Suburb, quarter or neighbourhood, e.g. `Down Beach`.
  final String? neighborhood;

  /// Street or road, e.g. `Mile 4 Road`.
  final String? street;

  bool get isEmpty =>
      (city ?? '').trim().isEmpty &&
      (neighborhood ?? '').trim().isEmpty &&
      (street ?? '').trim().isEmpty;

  @override
  String toString() =>
      'GeocodedPlace(city: $city, neighborhood: $neighborhood, street: $street)';
}

/// Turns a GPS fix into a town and neighbourhood name.
///
/// Implementations must never throw: a slow or offline lookup returns null, so
/// the exact coordinates stay on screen and the caller keeps its own fallback.
abstract class ReverseGeocoder {
  Future<GeocodedPlace?> lookup(double latitude, double longitude);
}

/// OpenStreetMap Nominatim over HTTPS.
///
/// One implementation for every platform on purpose. The `geocoding` plugin has
/// no web implementation, so a browser build using it either throws
/// `MissingPluginException` or resolves the wrong place; Nominatim answers the
/// same request from web, Android and iOS, which keeps a Limbe fix reading
/// "Limbe" everywhere.
///
/// Nominatim's usage policy asks for a descriptive User-Agent and light use: the
/// app only calls it when someone pins a spot, never while tracking a rider.
class NominatimReverseGeocoder implements ReverseGeocoder {
  const NominatimReverseGeocoder({
    this.timeout = const Duration(seconds: 8),
    this.language = 'en',
    this.client,
  });

  final Duration timeout;

  /// `accept-language` for the returned names ("en" or "fr").
  final String language;

  /// Injected by tests; a private client is opened per lookup otherwise.
  final http.Client? client;

  static const String _host = 'nominatim.openstreetmap.org';

  @override
  Future<GeocodedPlace?> lookup(double latitude, double longitude) async {
    final uri = Uri.https(_host, '/reverse', {
      'format': 'jsonv2',
      'lat': latitude.toStringAsFixed(6),
      'lon': longitude.toStringAsFixed(6),
      'zoom': '16',
      'addressdetails': '1',
      'accept-language': language,
    });
    final client = this.client ?? http.Client();
    try {
      final response = await client
          .get(
            uri,
            headers: const {
              'User-Agent': 'GazDirect/1.0 (gas delivery; contact@gazdirect.cm)',
              'Accept': 'application/json',
            },
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        debugPrint(
          'GazDirect: reverse geocoding returned ${response.statusCode}',
        );
        return null;
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) return null;
      return placeFromNominatim(decoded);
    } catch (error) {
      // Offline, blocked by CORS, slow, or a malformed body: the pin is still
      // the truth, so the caller keeps the coordinates and names the town from
      // its own centres.
      debugPrint('GazDirect: reverse geocoding unavailable ($error)');
      return null;
    } finally {
      if (this.client == null) client.close();
    }
  }
}

/// Reads the address block of a Nominatim `jsonv2` response.
///
/// Split out as a pure function so the field mapping is unit-tested without a
/// network call.
GeocodedPlace? placeFromNominatim(Map<String, dynamic> json) {
  final address = json['address'];
  if (address is! Map) {
    // A bare `display_name` is still better than nothing for the street.
    final display = (json['display_name'] as String?)?.trim();
    return display == null || display.isEmpty
        ? null
        : GeocodedPlace(street: display.split(',').first.trim());
  }

  String? text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  final place = GeocodedPlace(
    city:
        text(address['city']) ??
        text(address['town']) ??
        text(address['village']) ??
        text(address['municipality']),
    neighborhood:
        text(address['suburb']) ??
        text(address['neighbourhood']) ??
        text(address['quarter']) ??
        text(address['residential']) ??
        text(address['hamlet']),
    street:
        text(address['road']) ??
        text(address['pedestrian']) ??
        text(address['footway']) ??
        text(address['path']),
  );
  return place.isEmpty ? null : place;
}
