/// Row shape for the `delivery_zones` table.
class DeliveryZone {
  const DeliveryZone({
    required this.id,
    required this.name,
    required this.feeFcfa,
    required this.latitude,
    required this.longitude,
    this.city = '',
    this.distributorId = '',
  });

  final String id;
  final String name;
  final int feeFcfa;
  final double latitude;
  final double longitude;

  /// `delivery_zones.city`: the town whose depot charges this fee.
  final String city;

  /// `delivery_zones.distributor_id`: the depot that charges this fee.
  final String distributorId;

  /// The neighbourhood alone, without the city suffix.
  String get neighborhood => name.split(',').first.trim();

  DeliveryZone copyWith({int? feeFcfa}) => DeliveryZone(
        id: id,
        name: name,
        feeFcfa: feeFcfa ?? this.feeFcfa,
        latitude: latitude,
        longitude: longitude,
        city: city,
        distributorId: distributorId,
      );

  factory DeliveryZone.fromJson(Map<String, dynamic> json) => DeliveryZone(
        id: json['id'] as String,
        name: json['name'] as String,
        feeFcfa: (json['fee_fcfa'] as num).toInt(),
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        city: json['city'] as String? ?? '',
        distributorId: json['distributor_id'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'fee_fcfa': feeFcfa,
        'latitude': latitude,
        'longitude': longitude,
        'city': city,
        'distributor_id': distributorId,
      };
}

/// The launch catalogue's zones (the database now holds every city's zones).
const List<DeliveryZone> demoZones = [
  DeliveryZone(
    id: 'molyko',
    name: 'Molyko, Buea',
    feeFcfa: 800,
    latitude: 4.1480,
    longitude: 9.2930,
  ),
  DeliveryZone(
    id: 'great-soppo',
    name: 'Great Soppo, Buea',
    feeFcfa: 1200,
    latitude: 4.1660,
    longitude: 9.2750,
  ),
  DeliveryZone(
    id: 'mile-17',
    name: 'Mile 17, Buea',
    feeFcfa: 1500,
    latitude: 4.1330,
    longitude: 9.2900,
  ),
  DeliveryZone(
    id: 'bokwango',
    name: 'Bokwango, Buea',
    feeFcfa: 1000,
    latitude: 4.1465,
    longitude: 9.2570,
  ),
  DeliveryZone(
    id: 'limbe-mile-4',
    name: 'Mile 4, Limbe',
    feeFcfa: 2500,
    latitude: 4.0230,
    longitude: 9.2078,
  ),
  DeliveryZone(
    id: 'limbe-down-beach',
    name: 'Down Beach, Limbe',
    feeFcfa: 3000,
    latitude: 4.0148,
    longitude: 9.2095,
  ),
  DeliveryZone(
    id: 'limbe-newtown',
    name: 'Newtown, Limbe',
    feeFcfa: 2800,
    latitude: 4.0180,
    longitude: 9.1990,
  ),
  DeliveryZone(
    id: 'limbe-bota',
    name: 'Bota, Limbe',
    feeFcfa: 2200,
    latitude: 4.0290,
    longitude: 9.1830,
  ),
];
