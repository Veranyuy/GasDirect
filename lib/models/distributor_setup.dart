import 'dart:typed_data';

/// One cylinder the registering depot sells: its brand and size, the refill
/// price customers pay, and the optional price of a brand-new cylinder filled
/// with gas.
class SetupCylinder {
  const SetupCylinder({
    required this.brand,
    required this.sizeKg,
    required this.refillPriceFcfa,
    this.newCylinderPriceFcfa,
  });

  final String brand;
  final double sizeKg;
  final int refillPriceFcfa;
  final int? newCylinderPriceFcfa;

  Map<String, dynamic> toJson() => {
    'brand': brand,
    'size_kg': sizeKg,
    'refill_price_fcfa': refillPriceFcfa,
    'new_cylinder_price_fcfa': newCylinderPriceFcfa,
  };
}

/// One gas tool or accessory sold alongside the cylinders (a regulator, a hose,
/// a burner…). The photo is optional: it uploads once the registration has
/// created the row it belongs to.
class SetupShopItem {
  const SetupShopItem({
    required this.nameEn,
    required this.nameFr,
    required this.priceFcfa,
    this.category = 'accessories',
    this.stockQty = 10,
    this.photoBytes,
  });

  final String nameEn;
  final String nameFr;
  final int priceFcfa;
  final String category;
  final int stockQty;
  final Uint8List? photoBytes;
}

/// One neighbourhood the depot delivers to, with the fee it charges there.
///
/// [latitude]/[longitude] place the zone on the map; null lets the depot's own
/// pinned spot stand in, so a registered pin ranks the zone without the owner
/// typing coordinates again.
class SetupZone {
  const SetupZone({
    required this.neighborhood,
    required this.feeFcfa,
    this.latitude,
    this.longitude,
  });

  final String neighborhood;
  final int feeFcfa;
  final double? latitude;
  final double? longitude;
}

/// The whole storefront a depot configures while it registers: the cylinders it
/// sells with their refill prices, any gas equipment, and its delivery zones.
///
/// [isReady] is the rule the screen and the database both apply: at least one
/// priced cylinder and one delivery zone, so every depot that reaches the
/// platform owner already sells and delivers.
class DistributorSetup {
  const DistributorSetup({
    this.cylinders = const [],
    this.shopItems = const [],
    this.zones = const [],
  });

  final List<SetupCylinder> cylinders;
  final List<SetupShopItem> shopItems;
  final List<SetupZone> zones;

  bool get isReady => cylinders.isNotEmpty && zones.isNotEmpty;
}
