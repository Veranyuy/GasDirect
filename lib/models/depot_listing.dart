import '../utils/zone_coverage.dart';
import 'distributor.dart';

/// A point that stands for a depot on the map: the centre of one of its
/// delivery zones.
typedef DepotPoint = ({double latitude, double longitude});

/// One approved depot as a storefront card needs it: the depot row, the
/// cheapest refill it sells, the cheapest fee it charges, and the points that
/// place it on the map.
///
/// The marketplace reads all of it in one query, so a card never costs a round
/// trip of its own.
class DepotListing {
  const DepotListing({
    required this.depot,
    this.fromPriceFcfa,
    this.deliveryFeeFcfa,
    this.points = const [],
  });

  final Distributor depot;

  /// Cheapest cylinder refill on sale, or null when the depot has published no
  /// price yet.
  final int? fromPriceFcfa;

  /// Cheapest delivery fee across the depot's zones.
  final int? deliveryFeeFcfa;

  /// Coordinates of the depot's delivery zones, plus the exact spot the owner
  /// pinned at registration when they shared it.
  final List<DepotPoint> points;

  /// The depot's own pinned coordinates, when it has them.
  double? get latitude => depot.latitude;
  double? get longitude => depot.longitude;

  /// Shortest straight-line distance from a customer at [latitude],
  /// [longitude] to any of the depot's zones, or null when the depot has
  /// published no zone coordinates.
  double? distanceKmFrom(double latitude, double longitude) {
    double? best;
    for (final point in points) {
      if (point.latitude == 0 && point.longitude == 0) continue;
      final km =
          distanceKm(latitude, longitude, point.latitude, point.longitude);
      if (best == null || km < best) best = km;
    }
    return best;
  }

  /// Parses a `distributors` row with its `gas_products` and `delivery_zones`
  /// embedded. A missing embed means "nothing published yet", never an error.
  factory DepotListing.fromJson(Map<String, dynamic> json) {
    int? cheapestRefill;
    int? cheapestFee;
    final points = <DepotPoint>[];

    final products = json['gas_products'];
    if (products is List) {
      for (final row in products) {
        if (row is! Map) continue;
        if (row['is_available'] == false) continue;
        final price = (row['refill_price_fcfa'] as num?)?.toInt();
        if (price == null || price <= 0) continue;
        if (cheapestRefill == null || price < cheapestRefill) {
          cheapestRefill = price;
        }
      }
    }

    final zones = json['delivery_zones'];
    if (zones is List) {
      for (final row in zones) {
        if (row is! Map) continue;
        final fee = (row['delivery_fee_fcfa'] as num?)?.toInt();
        if (fee != null && fee >= 0 && (cheapestFee == null || fee < cheapestFee)) {
          cheapestFee = fee;
        }
        final lat = (row['latitude'] as num?)?.toDouble();
        final lng = (row['longitude'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          points.add((latitude: lat, longitude: lng));
        }
      }
    }

    final depot = Distributor.fromJson(json);
    // The pinned spot is the depot itself, so it is the first point: a customer
    // sees the distance to the gate they will collect from, not to the middle
    // of the nearest neighbourhood the depot serves.
    if (depot.hasPin &&
        (depot.latitude != 0 || depot.longitude != 0)) {
      points.insert(0, (latitude: depot.latitude!, longitude: depot.longitude!));
    }

    return DepotListing(
      depot: depot,
      fromPriceFcfa: cheapestRefill,
      deliveryFeeFcfa: cheapestFee,
      points: points,
    );
  }
}
