/// The cities GazDirect suggests first, in the order the pickers show them.
///
/// The app works nationwide: a depot, rider or customer in a town that is not
/// on this shortlist can still type their own city, because the database keeps
/// `city` free text.
const List<String> kCameroonCities = [
  'Buea',
  'Limbe',
  'Douala',
  'Yaoundé',
  'Bamenda',
  'Bafoussam',
  'Garoua',
  'Maroua',
  'Ngaoundéré',
  'Bertoua',
  'Ebolowa',
  'Kribi',
  'Kumba',
  'Nkongsamba',
  'Dschang',
  'Foumban',
  'Tiko',
  'Mutengene',
  'Loum',
  'Mbouda',
];

/// Trims a typed city and collapses inner runs of spaces, so "  Kumba  " is
/// stored as `Kumba`.
String normalizeCity(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

/// True when [city] is one of the shortlisted names, ignoring case.
bool isKnownCity(String city) {
  final wanted = normalizeCity(city).toLowerCase();
  return kCameroonCities.any((known) => known.toLowerCase() == wanted);
}

/// Trims an optional text column; a blank stored value reads as null so the UI
/// shows its own "not provided" copy.
String? _optionalText(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

/// Public Storage bucket depot photos upload to.
///
/// Separate from `shop-images` because the application form collects a
/// shop-front picture before the depot is approved, and that bucket accepts
/// approved owners only.
const String kDepotImagesBucket = 'depot-images';

/// Upload ceiling for one depot photo, matching the bucket's own limit.
const int kDepotPhotoMaxBytes = 5 * 1024 * 1024;

/// Where a distributor stands with the platform owner.
enum DistributorApproval {
  pending('pending'),
  approved('approved'),
  rejected('rejected'),
  suspended('suspended');

  const DistributorApproval(this.id);

  /// Value stored in `distributors.approval_status`.
  final String id;

  bool get isApproved => this == DistributorApproval.approved;

  static DistributorApproval fromId(String? id) => switch (id) {
    'approved' => approved,
    'rejected' => rejected,
    'suspended' => suspended,
    _ => pending,
  };
}

/// Row shape for the `distributors` table: one verified local gas depot.
class Distributor {
  const Distributor({
    required this.id,
    required this.businessName,
    required this.city,
    required this.phone,
    this.ownerUserId,
    this.neighborhood = '',
    this.depotAddress = '',
    this.logoUrl,
    this.registrationNumber,
    this.latitude,
    this.longitude,
    this.brandsCarried = const [],
    this.approvalStatus = DistributorApproval.pending,
    this.isOpen = true,
    this.rating = 5.0,
    this.ratingCount = 0,
    this.commissionRate = 0.05,
    this.isFeatured = false,
    this.featuredTagline,
    this.createdAt,
  });

  final String id;
  final String businessName;
  final String city;
  final String phone;
  final String? ownerUserId;
  final String neighborhood;
  final String depotAddress;
  final String? logoUrl;
  final String? registrationNumber;

  /// The exact spot the owner pinned at registration, when they shared it.
  /// Null means the depot is placed only by its delivery zones.
  final double? latitude;
  final double? longitude;

  final List<String> brandsCarried;
  final DistributorApproval approvalStatus;
  final bool isOpen;

  /// The live average of `order_reviews.depot_rating`; [ratingCount] is how
  /// many reviews back it. Zero means the depot has no review yet, and the
  /// seeded 5.0 is never shown.
  final double rating;
  final int ratingCount;

  /// Share of each delivered order the platform keeps (`0.05` = 5%).
  final double commissionRate;

  /// Paid placement: the platform console shows this depot in Home's Featured
  /// shelf. Owners can never set it themselves.
  final bool isFeatured;

  /// The short sponsor line shown under a featured depot; null when the
  /// platform did not write one.
  final String? featuredTagline;

  final DateTime? createdAt;

  bool get isApproved => approvalStatus.isApproved;

  /// Customers can order from an approved, open depot only.
  bool get canSell => isApproved && isOpen;

  String get locationLabel =>
      neighborhood.trim().isEmpty ? city : '$neighborhood, $city';

  String get brandsLabel => brandsCarried.join(' · ');

  /// True when the depot's own spot is known, so distance is measured to the
  /// depot itself rather than to the nearest neighbourhood it serves.
  bool get hasPin => latitude != null && longitude != null;

  Distributor copyWith({
    String? businessName,
    String? city,
    String? neighborhood,
    String? depotAddress,
    String? phone,
    String? logoUrl,
    String? registrationNumber,
    double? latitude,
    double? longitude,
    List<String>? brandsCarried,
    DistributorApproval? approvalStatus,
    bool? isOpen,
    double? rating,
    int? ratingCount,
    double? commissionRate,
    bool? isFeatured,
    String? featuredTagline,
    bool clearLogo = false,
    bool clearFeaturedTagline = false,
  }) => Distributor(
    id: id,
    businessName: businessName ?? this.businessName,
    city: city ?? this.city,
    phone: phone ?? this.phone,
    ownerUserId: ownerUserId,
    neighborhood: neighborhood ?? this.neighborhood,
    depotAddress: depotAddress ?? this.depotAddress,
    logoUrl: clearLogo ? null : (logoUrl ?? this.logoUrl),
    registrationNumber: registrationNumber ?? this.registrationNumber,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    brandsCarried: brandsCarried ?? this.brandsCarried,
    approvalStatus: approvalStatus ?? this.approvalStatus,
    isOpen: isOpen ?? this.isOpen,
    rating: rating ?? this.rating,
    ratingCount: ratingCount ?? this.ratingCount,
    commissionRate: commissionRate ?? this.commissionRate,
    isFeatured: isFeatured ?? this.isFeatured,
    featuredTagline: clearFeaturedTagline
        ? null
        : (featuredTagline ?? this.featuredTagline),
    createdAt: createdAt,
  );

  factory Distributor.fromJson(Map<String, dynamic> json) {
    // PostgREST embeds the live average as `rating_summary`. The seeded
    // `rating` column is only a fallback, and the count it comes with is what
    // tells the UI whether there is anything real to show.
    final summary = json['rating_summary'];
    final live = summary is Map ? summary : const <String, dynamic>{};

    return Distributor(
      id: json['id'] as String,
      businessName: json['business_name'] as String? ?? '',
      city: json['city'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      ownerUserId: json['owner_user_id'] as String?,
      neighborhood: json['neighborhood'] as String? ?? '',
      depotAddress: json['depot_address'] as String? ?? '',
      logoUrl: json['logo_url'] as String?,
      registrationNumber: json['registration_number'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      brandsCarried: switch (json['brands_carried']) {
        List<dynamic> list => [
          for (final brand in list)
            if (brand is String) brand,
        ],
        String text when text.isNotEmpty => [text],
        _ => const [],
      },
      approvalStatus: DistributorApproval.fromId(
        json['approval_status'] as String?,
      ),
      isOpen: json['is_open'] as bool? ?? true,
      rating:
          (live['rating'] as num?)?.toDouble() ??
          (json['rating'] as num?)?.toDouble() ??
          5.0,
      ratingCount: (live['review_count'] as num?)?.toInt() ?? 0,
      commissionRate: (json['commission_rate'] as num?)?.toDouble() ?? 0.05,
      isFeatured: json['is_featured'] as bool? ?? false,
      featuredTagline: _optionalText(json['featured_tagline']),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'business_name': businessName,
    'city': city,
    'phone': phone,
    'owner_user_id': ownerUserId,
    'neighborhood': neighborhood,
    'depot_address': depotAddress,
    'logo_url': logoUrl,
    'registration_number': registrationNumber,
    'latitude': latitude,
    'longitude': longitude,
    'brands_carried': brandsCarried,
    'approval_status': approvalStatus.id,
    'is_open': isOpen,
    'rating': rating,
    'commission_rate': commissionRate,
    'is_featured': isFeatured,
    'featured_tagline': featuredTagline,
    'created_at': createdAt?.toIso8601String(),
  };
}

/// What the "Register as a Gas Distributor" form collects.
class DistributorApplication {
  const DistributorApplication({
    required this.businessName,
    required this.city,
    required this.neighborhood,
    required this.depotAddress,
    required this.phone,
    required this.registrationNumber,
    this.latitude,
    this.longitude,
    this.brandsCarried = const [],
  });

  final String businessName;
  final String city;
  final String neighborhood;
  final String depotAddress;
  final String phone;

  /// Optional: a depot may trade before it has a NIU / RCCM.
  final String registrationNumber;

  /// The owner's pinned GPS fix, when they tapped "Use current location".
  final double? latitude;
  final double? longitude;

  final List<String> brandsCarried;
}

/// The distributor's own cash-on-delivery tally and commission owed.
class DistributorEarnings {
  const DistributorEarnings({
    this.todayOrders = 0,
    this.todayCashFcfa = 0,
    this.weekOrders = 0,
    this.weekCashFcfa = 0,
    this.todayCommissionFcfa = 0,
    this.weekCommissionFcfa = 0,
    this.pendingOrders = 0,
  });

  final int todayOrders;
  final int todayCashFcfa;
  final int weekOrders;
  final int weekCashFcfa;
  final int todayCommissionFcfa;
  final int weekCommissionFcfa;
  final int pendingOrders;

  static const DistributorEarnings empty = DistributorEarnings();

  factory DistributorEarnings.fromJson(
    Map<String, dynamic> json,
  ) => DistributorEarnings(
    todayOrders: (json['today_orders'] as num?)?.toInt() ?? 0,
    todayCashFcfa: (json['today_cash_fcfa'] as num?)?.toInt() ?? 0,
    weekOrders: (json['week_orders'] as num?)?.toInt() ?? 0,
    weekCashFcfa: (json['week_cash_fcfa'] as num?)?.toInt() ?? 0,
    todayCommissionFcfa: (json['today_commission_fcfa'] as num?)?.toInt() ?? 0,
    weekCommissionFcfa: (json['week_commission_fcfa'] as num?)?.toInt() ?? 0,
    pendingOrders: (json['pending_orders'] as num?)?.toInt() ?? 0,
  );
}

/// One row of `platform_analytics()`: a distributor, a city or the platform.
class PlatformAnalyticsRow {
  const PlatformAnalyticsRow({
    required this.scope,
    required this.city,
    required this.ordersCount,
    required this.gmvFcfa,
    required this.commissionFcfa,
    this.distributorId,
    this.businessName,
  });

  /// `distributor`, `city` or `platform`.
  final String scope;
  final String city;
  final String? distributorId;
  final String? businessName;
  final int ordersCount;
  final int gmvFcfa;
  final int commissionFcfa;

  bool get isDistributor => scope == 'distributor';
  bool get isCity => scope == 'city';
  bool get isPlatform => scope == 'platform';

  factory PlatformAnalyticsRow.fromJson(Map<String, dynamic> json) =>
      PlatformAnalyticsRow(
        scope: json['scope'] as String? ?? 'platform',
        city: json['city'] as String? ?? '',
        distributorId: json['distributor_id'] as String?,
        businessName: json['business_name'] as String?,
        ordersCount: (json['orders_count'] as num?)?.toInt() ?? 0,
        gmvFcfa: (json['gmv_fcfa'] as num?)?.toInt() ?? 0,
        commissionFcfa: (json['commission_fcfa'] as num?)?.toInt() ?? 0,
      );
}
