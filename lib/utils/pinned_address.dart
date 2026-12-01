import '../models/delivery_zone.dart';
import 'zone_coverage.dart';

/// Approximate town-centre coordinates for the shortlisted Cameroonian cities.
///
/// A GPS fix has no city name attached — the app has no geocoding service — so
/// the nearest of these centres names the town, and the owner can still edit
/// the field afterwards.
const Map<String, ({double latitude, double longitude})> kCityCenters = {
  'Buea': (latitude: 4.1527, longitude: 9.2920),
  'Limbe': (latitude: 4.0227, longitude: 9.1955),
  'Douala': (latitude: 4.0511, longitude: 9.7679),
  'Yaoundé': (latitude: 3.8480, longitude: 11.5021),
  'Bamenda': (latitude: 5.9597, longitude: 10.1459),
  'Bafoussam': (latitude: 5.4781, longitude: 10.4179),
  'Garoua': (latitude: 9.3017, longitude: 13.3921),
  'Maroua': (latitude: 10.5910, longitude: 14.3159),
  'Ngaoundéré': (latitude: 7.3167, longitude: 13.5833),
  'Bertoua': (latitude: 4.5772, longitude: 13.6846),
  'Ebolowa': (latitude: 2.9000, longitude: 11.1500),
  'Kribi': (latitude: 2.9372, longitude: 9.9076),
  'Kumba': (latitude: 4.6363, longitude: 9.4469),
  'Nkongsamba': (latitude: 4.9547, longitude: 9.9404),
  'Dschang': (latitude: 5.4466, longitude: 10.0533),
  'Foumban': (latitude: 5.7167, longitude: 10.9000),
  'Tiko': (latitude: 4.0750, longitude: 9.3600),
  'Mutengene': (latitude: 4.0833, longitude: 9.3167),
  'Loum': (latitude: 4.7167, longitude: 9.7333),
  'Mbouda': (latitude: 5.6267, longitude: 10.2544),
};

/// How far a fix may sit from a town centre and still be read as that town.
const double kCityMatchKm = 30;

/// How far a fix may sit from a published neighbourhood and still take its name.
const double kNeighborhoodMatchKm = 15;

/// The city a GPS fix belongs to: [preferred] when the pin is near that town's
/// centre (so a depot already typed as Buea is never renamed Tiko by a fix on
/// its border), otherwise the nearest shortlisted town, otherwise null.
String? cityForPin(
  double latitude,
  double longitude, {
  String? preferred,
  double maxKm = kCityMatchKm,
}) {
  final wanted = (preferred ?? '').trim().toLowerCase();
  if (wanted.isNotEmpty) {
    for (final entry in kCityCenters.entries) {
      if (entry.key.toLowerCase() != wanted) continue;
      final km = distanceKm(
        latitude,
        longitude,
        entry.value.latitude,
        entry.value.longitude,
      );
      if (km <= maxKm) return entry.key;
      break;
    }
  }

  String? best;
  var bestKm = double.infinity;
  for (final entry in kCityCenters.entries) {
    final km = distanceKm(
      latitude,
      longitude,
      entry.value.latitude,
      entry.value.longitude,
    );
    if (km < bestKm) {
      bestKm = km;
      best = entry.key;
    }
  }
  return bestKm <= maxKm ? best : null;
}

/// The published neighbourhood nearest a fix, when one is close enough to name
/// the depot's area. Zones come from the marketplace, so this works in every
/// town that has a depot rather than only where the app ships coordinates.
String? neighborhoodForPin(
  List<DeliveryZone> zones,
  double latitude,
  double longitude, {
  double maxKm = kNeighborhoodMatchKm,
}) {
  final zone = zoneForPin(zones, latitude, longitude, maxKm: maxKm);
  final label = zone?.neighborhood.trim() ?? '';
  if (label.isNotEmpty) return label;
  // A zone saved before the city split carries its area in the name only.
  final name = zone?.name.trim() ?? '';
  if (name.isEmpty) return null;
  final comma = name.indexOf(',');
  return (comma > 0 ? name.substring(0, comma) : name).trim();
}

/// What a GPS fix says about a depot's address: the town it falls in and the
/// neighbourhood around it, either of which may be unknown.
typedef PinnedAddress = ({String? city, String? neighborhood});

PinnedAddress pinnedAddressFor({
  required double latitude,
  required double longitude,
  String? preferredCity,
  List<DeliveryZone> zones = const [],
}) =>
    (
      city: cityForPin(latitude, longitude, preferred: preferredCity),
      neighborhood: neighborhoodForPin(zones, latitude, longitude),
    );
