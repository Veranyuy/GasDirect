import 'dart:convert';
import 'dart:typed_data';

/// Categories the shop may use, in the order the storefront lists them.
const List<String> kShopCategories = [
  'gas_accessory',
  'accessories',
  'kitchen',
  'household',
  'auto_part',
  'general',
];

/// Public Storage bucket the Admin Panel and the distributor portal upload
/// product photos to.
const String kShopImagesBucket = 'shop-images';

/// Upload ceiling for one product photo, matching the bucket's own limit.
const int kShopImageMaxBytes = 5 * 1024 * 1024;

/// Photos one shop item may carry: enough for a few angles, not an album.
const int kShopItemMaxPhotos = 8;

/// Trims and drops empty photo URLs, then removes duplicates while keeping the
/// order given, so the first entry stays the hero.
List<String> shopPhotoUrls(Iterable<String?> urls) {
  final photos = <String>[];
  for (final url in urls) {
    final clean = url?.trim() ?? '';
    if (clean.isEmpty || photos.contains(clean)) continue;
    photos.add(clean);
  }
  return photos;
}

/// Sniffs the content type from the file's magic bytes, so the bucket's
/// `allowed_mime_types` check passes whatever the phone called the file.
String shopImageContentType(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return 'image/jpeg';
}

/// File extension the bucket expects for [contentType].
String shopImageExtension(String contentType) => switch (contentType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'jpg',
    };

/// Storage path inside [bucket] (the public `shop-images` bucket by default)
/// for one of its public URLs, or null when [url] points somewhere else (a demo
/// server, an external link, another bucket).
///
/// Deleting a photo needs the object path, not the URL, and the caller may only
/// remove paths under its own `<distributor_id>/` folder.
String? shopImagePathFromUrl(
  String url, {
  String bucket = kShopImagesBucket,
}) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;
  final segments = uri.pathSegments;
  final marker = segments.indexOf('object');
  // `/storage/v1/object/public/<bucket>/<path…>`
  if (marker < 0 || segments.length < marker + 4) return null;
  if (segments[marker + 1] != 'public') return null;
  if (segments[marker + 2] != bucket) return null;
  final path = segments.sublist(marker + 3).join('/');
  return path.isEmpty ? null : path;
}

/// Row shape for the `shop_items` catalogue: gas parts, car parts and household
/// extras sold alongside a refill or on their own.
class ShopItem {
  const ShopItem({
    required this.id,
    required this.nameEn,
    required this.nameFr,
    required this.category,
    required this.priceFcfa,
    required this.stockQty,
    required this.isAvailable,
    required this.sortOrder,
    this.imageUrl,
    this.imageUrls = const [],
    this.distributorId = '',
  });

  final String id;

  /// `shop_items.distributor_id`: the depot that stocks this item.
  final String distributorId;
  final String nameEn;
  final String nameFr;

  /// One of [kShopCategories].
  final String category;
  final int priceFcfa;
  final int stockQty;
  final bool isAvailable;
  final int sortOrder;

  /// Hero photo: the `shop_items.image_url` column, which the database keeps
  /// equal to the first entry of [photoUrls]. Null draws a category tile.
  final String? imageUrl;

  /// Every photo in the vendor's order, hero first (`shop_items.image_urls`).
  /// Rows saved before the gallery existed only carry [imageUrl].
  final List<String> imageUrls;

  /// The photos to show, hero first: trimmed, without duplicates and capped at
  /// [kShopItemMaxPhotos].
  List<String> get photoUrls {
    final photos = shopPhotoUrls([imageUrl, ...imageUrls]);
    return photos.length > kShopItemMaxPhotos
        ? photos.sublist(0, kShopItemMaxPhotos)
        : photos;
  }

  /// The one photo the storefront thumbnails use.
  String? get heroImageUrl => photoUrls.isEmpty ? null : photoUrls.first;

  bool get inStock => isAvailable && stockQty > 0;
  bool get hasImage => photoUrls.isNotEmpty;

  ShopItem copyWith({
    String? nameEn,
    String? nameFr,
    String? category,
    int? priceFcfa,
    int? stockQty,
    bool? isAvailable,
    int? sortOrder,
    String? imageUrl,
    List<String>? imageUrls,
    String? distributorId,
  }) =>
      ShopItem(
        id: id,
        nameEn: nameEn ?? this.nameEn,
        nameFr: nameFr ?? this.nameFr,
        category: category ?? this.category,
        priceFcfa: priceFcfa ?? this.priceFcfa,
        stockQty: stockQty ?? this.stockQty,
        isAvailable: isAvailable ?? this.isAvailable,
        sortOrder: sortOrder ?? this.sortOrder,
        imageUrl: imageUrl ?? this.imageUrl,
        imageUrls: imageUrls ?? this.imageUrls,
        distributorId: distributorId ?? this.distributorId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_en': nameEn,
        'name_fr': nameFr,
        'category': category,
        'price_fcfa': priceFcfa,
        'stock_qty': stockQty,
        'is_available': isAvailable,
        'sort_order': sortOrder,
        'image_url': imageUrl,
        'image_urls': photoUrls,
        'distributor_id': distributorId,
      };

  factory ShopItem.fromJson(Map<String, dynamic> json) {
    final rawGallery = json['image_urls'];
    final photos = shopPhotoUrls([
      json['image_url'] as String?,
      for (final url in (rawGallery is List ? rawGallery : const []))
        if (url is String) url,
    ]);
    return ShopItem(
      id: json['id'] as String,
      nameEn: json['name_en'] as String? ?? '',
      nameFr: json['name_fr'] as String? ?? '',
      category: json['category'] as String? ?? 'general',
      priceFcfa: (json['price_fcfa'] as num?)?.toInt() ?? 0,
      stockQty: (json['stock_qty'] as num?)?.toInt() ?? 0,
      isAvailable: json['is_available'] as bool? ?? false,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      imageUrl: photos.isEmpty ? null : photos.first,
      imageUrls: photos,
      distributorId: json['distributor_id'] as String? ?? '',
    );
  }
}

/// One server-priced accessory line stored on `orders.accessory_items`.
class AccessoryLine {
  const AccessoryLine({
    required this.itemId,
    required this.nameEn,
    required this.nameFr,
    required this.category,
    required this.unitPriceFcfa,
    required this.quantity,
  });

  final String itemId;
  final String nameEn;
  final String nameFr;
  final String category;
  final int unitPriceFcfa;
  final int quantity;

  int get totalFcfa => unitPriceFcfa * quantity;

  factory AccessoryLine.fromShopItem(ShopItem item, int quantity) =>
      AccessoryLine(
        itemId: item.id,
        nameEn: item.nameEn,
        nameFr: item.nameFr,
        category: item.category,
        unitPriceFcfa: item.priceFcfa,
        quantity: quantity,
      );

  factory AccessoryLine.fromJson(Map<String, dynamic> json) => AccessoryLine(
        itemId: json['item_id'] as String? ?? '',
        nameEn: json['name_en'] as String? ?? '',
        nameFr: json['name_fr'] as String? ?? '',
        category: json['category'] as String? ?? 'accessories',
        unitPriceFcfa: (json['unit_price_fcfa'] as num?)?.toInt() ?? 0,
        quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      );

  /// Request shape sent on insert; the server prices the line.
  Map<String, dynamic> toJson() => {
        'item_id': itemId,
        'quantity': quantity,
      };

  /// Full stored snapshot, as `orders.accessory_items` keeps it.
  Map<String, dynamic> toSnapshot() => {
        'item_id': itemId,
        'name_en': nameEn,
        'name_fr': nameFr,
        'category': category,
        'unit_price_fcfa': unitPriceFcfa,
        'quantity': quantity,
        'total_fcfa': totalFcfa,
      };
}

/// Reads the `orders.accessory_items` jsonb column (or a draft's list).
List<AccessoryLine> accessoryLinesFromJson(Object? value) {
  final decoded = switch (value) {
    null => null,
    String text => _decode(text),
    _ => value,
  };
  if (decoded is! List) return const [];
  return [
    for (final line in decoded)
      if (line is Map)
        AccessoryLine.fromJson(Map<String, dynamic>.from(line)),
  ];
}

Object? _decode(String text) {
  if (text.trim().isEmpty) return null;
  try {
    return jsonDecode(text);
  } catch (_) {
    return null;
  }
}

/// Offline/demo catalogue mirroring the seeded Supabase rows.
const List<ShopItem> demoShopItems = [
  ShopItem(
    id: 'shop-hose-pipe',
    nameEn: 'Reinforced Gas Hose Pipe',
    nameFr: 'Tuyau de gaz renforcé',
    category: 'accessories',
    priceFcfa: 1500,
    stockQty: 40,
    isAvailable: true,
    sortOrder: 10,
  ),
  ShopItem(
    id: 'shop-regulator',
    nameEn: 'Regulator / Valve Head',
    nameFr: 'Détendeur / tête de valve',
    category: 'accessories',
    priceFcfa: 2500,
    stockQty: 25,
    isAvailable: true,
    sortOrder: 20,
  ),
  ShopItem(
    id: 'shop-hose-clamps',
    nameEn: 'Hose Clamp Set',
    nameFr: 'Jeu de colliers de serrage',
    category: 'accessories',
    priceFcfa: 500,
    stockQty: 60,
    isAvailable: true,
    sortOrder: 30,
  ),
  ShopItem(
    id: 'shop-lighter',
    nameEn: 'Lighter / Igniter',
    nameFr: 'Allume-gaz',
    category: 'accessories',
    priceFcfa: 300,
    stockQty: 80,
    isAvailable: true,
    sortOrder: 40,
  ),
  ShopItem(
    id: 'shop-leak-spray',
    nameEn: 'Gas Leak Test Spray',
    nameFr: 'Spray détecteur de fuite',
    category: 'accessories',
    priceFcfa: 1200,
    stockQty: 30,
    isAvailable: true,
    sortOrder: 50,
  ),
  ShopItem(
    id: 'shop-burner-head',
    nameEn: 'Gas Stove Burner Head',
    nameFr: 'Brûleur de réchaud',
    category: 'kitchen',
    priceFcfa: 3000,
    stockQty: 18,
    isAvailable: true,
    sortOrder: 60,
  ),
  ShopItem(
    id: 'shop-frying-pan',
    nameEn: 'Non-stick Frying Pan',
    nameFr: 'Poêle antiadhésive',
    category: 'kitchen',
    priceFcfa: 4500,
    stockQty: 15,
    isAvailable: true,
    sortOrder: 70,
  ),
  ShopItem(
    id: 'shop-kettle',
    nameEn: 'Electric Kettle 1.7 L',
    nameFr: 'Bouilloire électrique 1,7 L',
    category: 'kitchen',
    priceFcfa: 7000,
    stockQty: 12,
    isAvailable: true,
    sortOrder: 80,
  ),
  ShopItem(
    id: 'shop-led-bulb',
    nameEn: 'LED Bulb 9 W',
    nameFr: 'Ampoule LED 9 W',
    category: 'household',
    priceFcfa: 1000,
    stockQty: 50,
    isAvailable: true,
    sortOrder: 90,
  ),
  ShopItem(
    id: 'shop-extension-cord',
    nameEn: 'Extension Cord 3 m',
    nameFr: 'Rallonge 3 m',
    category: 'household',
    priceFcfa: 2000,
    stockQty: 35,
    isAvailable: true,
    sortOrder: 100,
  ),
  ShopItem(
    id: 'shop-laundry-basket',
    nameEn: 'Laundry Basket',
    nameFr: 'Panier à linge',
    category: 'household',
    priceFcfa: 2500,
    stockQty: 20,
    isAvailable: true,
    sortOrder: 110,
  ),
];
