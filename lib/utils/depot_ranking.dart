import '../models/depot_listing.dart';

/// The Market tab's order: every approved depot, nearest first when the
/// customer's position is known, so a depot in the next town is still offered
/// when their own city has none. Without a fix the selected city leads, then
/// the rest, each group alphabetical.
List<DepotListing> rankMarketListings(
  List<DepotListing> listings, {
  double? latitude,
  double? longitude,
  String homeCity = '',
}) {
  final hasFix =
      latitude != null &&
      longitude != null &&
      (latitude != 0 || longitude != 0);
  final ranked = [...listings];
  ranked.sort((a, b) {
    if (hasFix) {
      final distanceA = a.distanceKmFrom(latitude, longitude);
      final distanceB = b.distanceKmFrom(latitude, longitude);
      if (distanceA != null && distanceB != null && distanceA != distanceB) {
        return distanceA.compareTo(distanceB);
      }
      if (distanceA != null && distanceB == null) return -1;
      if (distanceA == null && distanceB != null) return 1;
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

/// Orders storefront listings for a customer at [latitude], [longitude].
///
/// With a known fix the closest depot comes first, measured from the customer
/// to the depot's nearest delivery zone; depots that published no coordinates
/// follow, alphabetically. Without a fix the list keeps the order the query
/// returned — alphabetical by business name.
List<DepotListing> rankDepotsByDistance(
  List<DepotListing> listings, {
  double? latitude,
  double? longitude,
}) {
  final lat = latitude;
  final lng = longitude;
  final hasFix = lat != null && lng != null && (lat != 0 || lng != 0);
  final ranked = [...listings];
  ranked.sort((a, b) {
    if (hasFix) {
      final distanceA = a.distanceKmFrom(lat, lng);
      final distanceB = b.distanceKmFrom(lat, lng);
      if (distanceA != null && distanceB != null && distanceA != distanceB) {
        return distanceA.compareTo(distanceB);
      }
      if (distanceA != null && distanceB == null) return -1;
      if (distanceA == null && distanceB != null) return 1;
    }
    return a.depot.businessName.toLowerCase().compareTo(
      b.depot.businessName.toLowerCase(),
    );
  });
  return ranked;
}
