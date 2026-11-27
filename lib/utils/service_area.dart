import '../models/delivery_zone.dart';

/// Rectangular service boundaries for the two launch cities.
///
/// A pin inside either boundary is deliverable; anything else is out of area.
class ServiceArea {
  const ServiceArea({
    required this.city,
    required this.minLatitude,
    required this.maxLatitude,
    required this.minLongitude,
    required this.maxLongitude,
  });

  final String city;
  final double minLatitude;
  final double maxLatitude;
  final double minLongitude;
  final double maxLongitude;

  bool contains(double latitude, double longitude) =>
      latitude >= minLatitude &&
      latitude <= maxLatitude &&
      longitude >= minLongitude &&
      longitude <= maxLongitude;
}

/// Buea: Molyko, Great Soppo, Mile 17, Bokwango.
const ServiceArea bueaServiceArea = ServiceArea(
  city: 'Buea',
  minLatitude: 4.1000,
  maxLatitude: 4.2100,
  minLongitude: 9.2000,
  maxLongitude: 9.3600,
);

/// Limbe: Mile 4, Down Beach, Newtown, Bota.
const ServiceArea limbeServiceArea = ServiceArea(
  city: 'Limbe',
  minLatitude: 3.9700,
  maxLatitude: 4.0700,
  minLongitude: 9.1400,
  maxLongitude: 9.2600,
);

const List<ServiceArea> serviceAreas = [bueaServiceArea, limbeServiceArea];

bool isInServiceArea(double latitude, double longitude) =>
    serviceAreas.any((area) => area.contains(latitude, longitude));

ServiceArea? serviceAreaFor(double latitude, double longitude) {
  for (final area in serviceAreas) {
    if (area.contains(latitude, longitude)) return area;
  }
  return null;
}

/// Closest catalog zone to a pin, used to price the delivery.
///
/// Pass [city] to keep the search inside the city that owns the pin, so a
/// Buea address can never be priced with a Limbe zone (or the reverse).
DeliveryZone? nearestZone(
  List<DeliveryZone> zones,
  double latitude,
  double longitude, {
  String? city,
}) {
  DeliveryZone? best;
  var bestDistance = double.infinity;
  for (final zone in zones) {
    if (city != null && !zone.name.toLowerCase().endsWith(city.toLowerCase())) {
      continue;
    }
    final dLat = zone.latitude - latitude;
    final dLng = zone.longitude - longitude;
    final distance = dLat * dLat + dLng * dLng;
    if (distance < bestDistance) {
      bestDistance = distance;
      best = zone;
    }
  }
  return best;
}
