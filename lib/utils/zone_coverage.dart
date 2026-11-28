import 'dart:math' as math;

import '../models/delivery_zone.dart';

/// How far a pin may sit from the nearest neighbourhood a city's depots serve
/// before it is treated as undeliverable. It is a distance, not a city box, so
/// the same guard works in every town.
const double kMaxDeliveryRadiusKm = 25;

/// True when [zone] belongs to [city].
///
/// `delivery_zones.city` is authoritative; rows saved before zones carried a
/// city fall back to the "Neighbourhood, City" name.
bool zoneServesCity(DeliveryZone zone, String city) {
  final wanted = city.trim().toLowerCase();
  if (wanted.isEmpty) return true;
  final stored = zone.city.trim().toLowerCase();
  if (stored.isNotEmpty) return stored == wanted;
  return zone.name.trim().toLowerCase().endsWith(wanted);
}

/// The zones a customer browsing [city] can be priced with — the selected
/// depot's active `delivery_zones` in that city. Empty when no depot there has
/// opened a zone yet.
List<DeliveryZone> zonesForCity(List<DeliveryZone> zones, String city) => [
      for (final zone in zones)
        if (zoneServesCity(zone, city)) zone,
    ];

/// Rough great-circle distance in kilometres; only used to reject pins that are
/// nowhere near the city's delivery zones.
double distanceKm(
  double fromLatitude,
  double fromLongitude,
  double toLatitude,
  double toLongitude,
) {
  const kmPerDegreeLatitude = 110.574;
  final midLatitude = (fromLatitude + toLatitude) / 2 * math.pi / 180;
  final kmPerDegreeLongitude = 111.320 * math.cos(midLatitude);
  final dLat = (toLatitude - fromLatitude) * kmPerDegreeLatitude;
  final dLng = (toLongitude - fromLongitude) * kmPerDegreeLongitude;
  return math.sqrt(dLat * dLat + dLng * dLng);
}

/// Closest zone to a pin, used to price the delivery.
///
/// Returns null when [zones] is empty, or when the closest one is farther than
/// [maxKm]. Pass `maxKm: null` to accept the closest zone whatever the
/// distance (used to re-seed a pin saved in another city).
DeliveryZone? zoneForPin(
  List<DeliveryZone> zones,
  double latitude,
  double longitude, {
  double? maxKm = kMaxDeliveryRadiusKm,
}) {
  DeliveryZone? best;
  var bestKm = double.infinity;
  for (final zone in zones) {
    final km = distanceKm(latitude, longitude, zone.latitude, zone.longitude);
    if (km < bestKm) {
      bestKm = km;
      best = zone;
    }
  }
  if (best == null) return null;
  if (maxKm != null && bestKm > maxKm) return null;
  return best;
}
