import '../models/depot_listing.dart';

/// Orders depot listings for a customer at [latitude], [longitude].
///
/// With a position the closest depot leads, measured from the customer to the
/// depot's nearest pinned spot or delivery zone; depots that published no
/// coordinates follow. Without a position the selected [homeCity]'s depots
/// lead, then the rest. Ties and the no-fix case fall back to that city
/// grouping and then to the business name, so the order never depends on the
/// order the query returned.
List<DepotListing> rankDepotListings(
  List<DepotListing> listings, {
  double? latitude,
  double? longitude,
  String homeCity = '',
}) {
  final lat = latitude;
  final lng = longitude;
  final hasFix = lat != null && lng != null;
  final ranked = [...listings];
  ranked.sort((a, b) {
    if (hasFix) {
      final distanceA = a.distanceKmFrom(lat, lng);
      final distanceB = b.distanceKmFrom(lat, lng);
      if (distanceA == null && distanceB != null) return 1;
      if (distanceA != null && distanceB == null) return -1;
      if (distanceA != null && distanceB != null && distanceA != distanceB) {
        return distanceA.compareTo(distanceB);
      }
    }
    if (homeCity.isNotEmpty) {
      final aLocal = a.depot.city == homeCity;
      final bLocal = b.depot.city == homeCity;
      if (aLocal != bLocal) return aLocal ? -1 : 1;
    }
    return a.depot.businessName.toLowerCase().compareTo(
      b.depot.businessName.toLowerCase(),
    );
  });
  return ranked;
}
