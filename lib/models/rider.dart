/// Where a rider stands with the admin team.
///
/// A self-registered rider starts `pending` and only an admin moves the row to
/// `approved`, `rejected` or `suspended`. Rows that predate registration (and
/// the rider card returned for a customer's own delivery) carry no verdict, so
/// they read as approved.
enum RiderApproval {
  pending('pending'),
  approved('approved'),
  rejected('rejected'),
  suspended('suspended');

  const RiderApproval(this.id);

  /// Value stored in `riders.approval_status`.
  final String id;

  bool get isApproved => this == RiderApproval.approved;

  static RiderApproval fromId(String? id) => switch (id) {
        'pending' => pending,
        'rejected' => rejected,
        'suspended' => suspended,
        _ => approved,
      };
}

/// Row shape for the `riders` table.
class Rider {
  const Rider({
    required this.id,
    required this.name,
    required this.bikePlate,
    required this.phone,
    this.userId,
    this.city = 'Buea',
    this.vehicleType = 'motorbike',
    this.idNumber,
    this.usesApp = true,
    this.approvalStatus = RiderApproval.approved,
    this.rating = 4.9,
    this.ratingCount = 0,
    this.latitude = 4.152,
    this.longitude = 9.296,
    this.isOnline = true,
    this.distributorId = '',
  });

  final String id;

  /// `riders.distributor_id`: the depot this rider rides for.
  final String distributorId;
  final String name;

  /// `riders.bike_plate` — the plate printed on the bike or tricycle.
  final String bikePlate;
  final String phone;

  /// The account that applied to ride; null for a phone-only rider an admin
  /// created without an app login.
  final String? userId;

  /// `riders.city` — the town this rider delivers in.
  final String city;

  /// `riders.vehicle_type`: `motorbike` or `tricycle`.
  final String vehicleType;

  /// `riders.id_number` (national ID or licence). Admin eyes only.
  final String? idNumber;

  /// `riders.uses_app`: true for a smartphone rider who updates deliveries in
  /// the app, false for a rider dispatched by phone with no live GPS.
  final bool usesApp;

  final RiderApproval approvalStatus;

  /// The live average of this rider's `rider_rating`s; [ratingCount] is how
  /// many reviews back it. Zero means no review yet, and the seeded 4.9 is
  /// never shown.
  final double rating;
  final int ratingCount;

  /// Last known GPS fix (`riders.current_lat` / `current_lng`).
  final double latitude;
  final double longitude;
  final bool isOnline;

  /// The plate shown to the customer; `plate_number` falls back to the plate on
  /// rows stored before it existed.
  String get plateNumber =>
      (bikePlate.trim().isEmpty ? '—' : bikePlate.trim()).toUpperCase();

  bool get isTricycle => vehicleType == 'tricycle';

  bool get isApproved => approvalStatus.isApproved;

  /// True when this rider covers [city]. An order saved without a city keeps
  /// every rider eligible instead of blocking dispatch.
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
    RiderApproval? approvalStatus,
    String? vehicleType,
    String? idNumber,
    String? distributorId,
  }) =>
      Rider(
        id: id,
        name: name,
        bikePlate: bikePlate,
        phone: phone,
        userId: userId,
        city: city ?? this.city,
        vehicleType: vehicleType ?? this.vehicleType,
        idNumber: idNumber ?? this.idNumber,
        usesApp: usesApp ?? this.usesApp,
        approvalStatus: approvalStatus ?? this.approvalStatus,
        rating: rating,
        ratingCount: ratingCount,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        isOnline: isOnline ?? this.isOnline,
        distributorId: distributorId ?? this.distributorId,
      );

  factory Rider.fromJson(Map<String, dynamic> json) {
    // `rating_summary` is the embedded live average; `guest_order_rider`
    // returns the same numbers flat. Neither exists for an unreviewed rider.
    final summary = json['rating_summary'];
    final live = summary is Map ? summary : const <String, dynamic>{};

    return Rider(
        id: json['id'] as String,
        name: (json['full_name'] ?? json['name']) as String? ?? 'Rider',
        bikePlate: (json['plate_number'] as String?) ??
            (json['bike_plate'] as String?) ??
            '—',
        phone: json['phone'] as String? ?? '',
        userId: json['user_id'] as String?,
        city: json['city'] as String? ?? 'Buea',
        vehicleType: json['vehicle_type'] as String? ?? 'motorbike',
        idNumber: json['id_number'] as String?,
        usesApp: json['uses_app'] as bool? ?? true,
        approvalStatus: RiderApproval.fromId(json['approval_status'] as String?),
        rating: (live['rating'] as num?)?.toDouble() ??
            (json['rating'] as num?)?.toDouble() ??
            4.9,
        ratingCount: (live['review_count'] as num?)?.toInt() ??
            (json['review_count'] as num?)?.toInt() ??
            0,
        latitude: (json['current_lat'] as num?)?.toDouble() ??
            (json['latitude'] as num?)?.toDouble() ??
            4.152,
        longitude: (json['current_lng'] as num?)?.toDouble() ??
            (json['longitude'] as num?)?.toDouble() ??
            9.296,
        isOnline: json['is_online'] as bool? ?? true,
        distributorId: json['distributor_id'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'bike_plate': bikePlate,
        'phone': phone,
        'user_id': userId,
        'city': city,
        'vehicle_type': vehicleType,
        'id_number': idNumber,
        'uses_app': usesApp,
        'approval_status': approvalStatus.id,
        'rating': rating,
        'current_lat': latitude,
        'current_lng': longitude,
        'is_online': isOnline,
        'distributor_id': distributorId,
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
  ratingCount: 64,
);
