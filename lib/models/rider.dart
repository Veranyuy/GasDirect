/// Row shape for the `riders` table.
class Rider {
  const Rider({
    required this.id,
    required this.name,
    required this.bikePlate,
    required this.phone,
    this.city = 'Buea',
    this.usesApp = true,
    this.rating = 4.9,
    this.latitude = 4.152,
    this.longitude = 9.296,
    this.isOnline = true,
  });

  final String id;
  final String name;
  final String bikePlate;
  final String phone;

  /// `riders.city` — a rider serves either Buea or Limbe.
  final String city;

  /// `riders.uses_app`: true for a smartphone rider who updates deliveries in
  /// the app, false for a rider dispatched by phone with no live GPS.
  final bool usesApp;

  final double rating;

  /// Last known GPS fix (`riders.current_lat` / `current_lng`).
  final double latitude;
  final double longitude;
  final bool isOnline;

  /// True when this rider covers [city] (Buea / Limbe). An order saved without
  /// a city keeps every rider eligible instead of blocking dispatch.
  bool serves(String city) {
    final target = city.trim().toLowerCase();
    return target.isEmpty || this.city.trim().toLowerCase() == target;
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts[1].substring(0, 1))
        .toUpperCase();
  }

  Rider copyWith({
    double? latitude,
    double? longitude,
    bool? isOnline,
    String? city,
    bool? usesApp,
  }) =>
      Rider(
        id: id,
        name: name,
        bikePlate: bikePlate,
        phone: phone,
        city: city ?? this.city,
        usesApp: usesApp ?? this.usesApp,
        rating: rating,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        isOnline: isOnline ?? this.isOnline,
      );

  factory Rider.fromJson(Map<String, dynamic> json) => Rider(
        id: json['id'] as String,
        name: (json['full_name'] ?? json['name']) as String? ?? 'Rider',
        bikePlate: json['bike_plate'] as String? ?? '—',
        phone: json['phone'] as String? ?? '',
        city: json['city'] as String? ?? 'Buea',
        usesApp: json['uses_app'] as bool? ?? true,
        rating: (json['rating'] as num?)?.toDouble() ?? 4.9,
        latitude: (json['current_lat'] as num?)?.toDouble() ??
            (json['latitude'] as num?)?.toDouble() ??
            4.152,
        longitude: (json['current_lng'] as num?)?.toDouble() ??
            (json['longitude'] as num?)?.toDouble() ??
            9.296,
        isOnline: json['is_online'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'bike_plate': bikePlate,
        'phone': phone,
        'city': city,
        'uses_app': usesApp,
        'rating': rating,
        'current_lat': latitude,
        'current_lng': longitude,
        'is_online': isOnline,
      };
}

/// Riders who cover [city], so a Limbe delivery is never handed to a Buea
/// rider.
List<Rider> ridersForCity(List<Rider> riders, String city) => [
      for (final rider in riders)
        if (rider.serves(city)) rider,
    ];

const Rider demoRider = Rider(
  id: 'rider-emmanuel',
  name: 'Emmanuel N.',
  bikePlate: 'SW 451 BH',
  phone: '+237677451821',
);
