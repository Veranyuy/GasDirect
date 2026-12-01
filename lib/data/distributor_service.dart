import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash_reconciliation.dart';
import '../models/delivery_zone.dart';
import '../models/depot_listing.dart';
import '../models/distributor.dart';
import '../models/distributor_setup.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/order_decline.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import '../models/shop_item.dart';
import '../utils/payment_phone.dart';
import 'business_day.dart';
import 'order_mapper.dart';

/// Reads a depot with its live review average, so the seeded `rating` column
/// is never what the app shows.
const String _depotSelect =
    '*, rating_summary:distributor_ratings(rating, review_count)';

/// A depot plus everything a storefront card shows, in the same query: the
/// refills it sells, and the zones that give it a fee and a position.
const String _listingSelect =
    '$_depotSelect, gas_products(refill_price_fcfa, is_available), '
    'delivery_zones(latitude, longitude, delivery_fee_fcfa)';

/// Each handover with the corrections the depot signed onto it, so a receipt is
/// read as filed plus its deltas in one query.
const String _handoverSelect =
    '*,adjustments:cash_handover_adjustments(delta_fcfa,reason,created_at,adjusted_by_name)';

/// Why a distributor application or a depot action was refused.
enum DistributorFailure {
  /// No signed-in account, so there is nothing to own the depot.
  notSignedIn,

  /// This account already runs a depot.
  alreadyRegistered,

  /// A field is missing, a city is not served, or a phone is malformed.
  invalid,

  /// The depot is pending, rejected or suspended: no portal yet.
  notApproved,

  /// The depot tried to touch another depot's row. The database refuses this
  /// with RLS; the mock mirrors it so tests can prove the isolation.
  forbidden,

  /// The server accepted the request but refused the change itself.
  rejected,

  /// The request never reached Supabase.
  unavailable,
}

class DistributorException implements Exception {
  const DistributorException(this.failure);

  final DistributorFailure failure;

  @override
  String toString() => 'DistributorException($failure)';
}

/// What a registration leaves behind: the pending depot and the shop items it
/// created, so the photos picked for them can be attached to their own rows.
class DistributorRegistration {
  const DistributorRegistration({
    required this.depot,
    this.shopItemIds = const [],
  });

  final Distributor depot;

  /// The created `shop_items` ids, in the order the accessories were sent.
  final List<String> shopItemIds;
}

/// Everything a depot, its riders and the platform console need.
///
/// Every call runs as the signed-in Supabase user, so the tenant policies — not
/// the UI — decide what a distributor may read or write.
abstract class DistributorGateway {
  /// Approved depots, optionally narrowed to one city. Public: customers read
  /// this without signing in.
  Future<List<Distributor>> approved({String? city});

  /// Approved depots with what a storefront card shows: the cheapest refill on
  /// sale, the cheapest delivery fee, and the coordinates of their zones.
  Future<List<DepotListing>> listings({String? city});

  /// The signed-in account's own depot, whatever its approval status.
  Future<Distributor?> mine();

  /// Registers the one depot this account may have: the profile, the cylinders
  /// it priced, any gas equipment and its delivery zones. Everything lands in
  /// one transaction, `pending`, so an approved depot needs no extra setup.
  Future<DistributorRegistration> apply(
    DistributorApplication application,
    DistributorSetup setup,
  );

  /// Owner-editable profile fields (the verdict and commission stay server).
  ///
  /// [latitude]/[longitude] replace the depot's pinned spot when both are
  /// given, so a depot that moved or was mis-pinned can be corrected; passing
  /// neither leaves the stored pin alone.
  Future<Distributor> updateProfile({
    required String id,
    required String businessName,
    required String neighborhood,
    required String depotAddress,
    required String phone,
    required List<String> brandsCarried,
    double? latitude,
    double? longitude,
  });

  Future<Distributor> setOpen(String id, bool isOpen);

  // --- Portal reads -------------------------------------------------------

  Future<List<Order>> orders(String distributorId);

  Future<List<GasProduct>> products(String distributorId);

  Future<List<ShopItem>> shopItems(String distributorId);

  Future<List<DeliveryZone>> zones(String distributorId);

  Future<List<Rider>> riders(String distributorId);

  Future<DistributorEarnings> earnings();

  /// Per-rider cash due against delivered cash orders for [day], with the
  /// handover each rider confirmed and the variance between them.
  Future<CashReconciliation> cashDay(String distributorId, {DateTime? day});

  /// Signs a correction onto a confirmed handover: the receipt keeps the amount
  /// the rider filed and the difference is recorded with [reason], so a mistyped
  /// figure can be fixed without rewriting the day. Only the depot that owns the
  /// receipt, or an admin, may correct it.
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  });

  /// Earlier business days whose delivered cash has no confirmed handover, so
  /// a backlog from a day nobody opened is visible without paging through the
  /// calendar. Cash with no rider is not part of it: nobody can confirm it.
  Future<List<OpenCashDay>> openCashDays(String distributorId, {int days = 14});

  // --- Catalogue and zone management --------------------------------------

  Future<GasProduct> saveProduct({
    String? id,
    required String distributorId,
    required String brand,
    required double sizeKg,
    required int priceFcfa,
    required bool isAvailable,
    int sortOrder = 100,
  });

  Future<ShopItem> saveShopItem({
    String? id,
    required String distributorId,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,

    /// Every photo, hero first. When given, it replaces the item's gallery;
    /// a null list leaves the stored photos alone.
    List<String>? imageUrls,
    int sortOrder = 0,
  });

  /// Uploads one product photo to `shop-images/<distributorId>/…` and returns
  /// its public URL. Storage policies accept the depot's own folder only.
  Future<String> uploadShopImage({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  });

  /// Removes one of the depot's own photos from `shop-images`, so replacing or
  /// clearing an item's photo never leaves the old object behind. A URL outside
  /// the bucket is ignored; one in another depot's folder is refused.
  Future<void> deleteShopImage({
    required String distributorId,
    required String imageUrl,
  });

  /// Uploads the depot's shop-front photo to `depot-images/<distributorId>/…`
  /// and returns its public URL. The owner may write this folder before the
  /// depot is approved, so the photo picked on the application form lands with
  /// the application.
  Future<String> uploadDepotPhoto({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  });

  /// Removes one of the depot's own photos from `depot-images`. A URL outside
  /// the bucket is ignored; one in another depot's folder is refused.
  Future<void> deleteDepotPhoto({
    required String distributorId,
    required String imageUrl,
  });

  /// Stores the depot's public photo URL on `logo_url`, or clears it when
  /// [url] is null.
  Future<Distributor> setLogo(String id, String? url);

  Future<DeliveryZone> saveZone({
    String? id,
    required String distributorId,
    required String city,
    required String neighborhood,
    required int feeFcfa,
  });

  Future<void> deleteZone(String id);

  // --- Riders and dispatch -------------------------------------------------

  /// Adds a phone-call rider, or edits one of the depot's riders. A rider
  /// created here by the owner is approved, exactly like an admin-vouched row.
  Future<Rider> saveRider({
    String? id,
    required String distributorId,
    required String name,
    required String phone,
    required String plate,
    required String city,
    String vehicleType = 'motorbike',
    String? idNumber,
    bool usesApp = true,
    bool isOnline = false,
    RiderApproval approvalStatus = RiderApproval.approved,
  });

  Future<Rider> setRiderApproval(String id, RiderApproval approval);

  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked});

  /// Moves the order one step forward.
  Future<Order> advanceOrder(Order order);

  /// Closes the delivery: `arrived` then `delivered`, like the ops console.
  Future<Order> completeOrder(Order order);

  /// Accepts an incoming order for this depot. The database proves the caller
  /// owns the depot (or is an admin) and only answers an order still waiting.
  Future<Order> acceptOrder(Order order);

  /// Declines an incoming order with the reason the customer will read. The
  /// order closes as cancelled and its reserved extras go back on the shelf.
  Future<Order> declineOrder(
    Order order, {
    required DepotDeclineReason reason,
    String note = '',
  });

  // --- Platform console ----------------------------------------------------

  Future<List<Distributor>> all();

  Future<Distributor> setApproval(String id, DistributorApproval status);

  Future<Distributor> setCommission(String id, double rate);

  /// Paid placement: marks [id] as featured on Home, with an optional sponsor
  /// line. Only the platform console may call this; the database pins both
  /// fields for owner updates.
  Future<Distributor> setFeatured(
    String id, {
    required bool featured,
    String? tagline,
  });

  /// The depot owner's sign-in email per distributor id, for the platform
  /// console's details sheet. Empty when the lookup is unavailable.
  Future<Map<String, String>> ownerEmails();

  Future<List<PlatformAnalyticsRow>> analytics();
}

class SupabaseDistributorGateway implements DistributorGateway {
  SupabaseDistributorGateway({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  SupabaseClient get _authed {
    if (_client.auth.currentUser == null) {
      throw const DistributorException(DistributorFailure.notSignedIn);
    }
    return _client;
  }

  @override
  Future<List<Distributor>> approved({String? city}) async {
    final query = _client
        .from('distributors')
        .select(_depotSelect)
        .eq('approval_status', 'approved');
    final filtered = city == null ? query : query.eq('city', city);
    // A depot with no review has no average to rank by, so the list stays
    // alphabetical instead of leaning on the seeded column.
    final rows = await filtered.order('business_name', ascending: true);
    return [for (final row in rows) Distributor.fromJson(row)];
  }

  @override
  Future<List<DepotListing>> listings({String? city}) async {
    final query = _client
        .from('distributors')
        .select(_listingSelect)
        .eq('approval_status', 'approved');
    final filtered = city == null ? query : query.eq('city', city);
    try {
      final rows = await filtered.order('business_name', ascending: true);
      return [for (final row in rows) DepotListing.fromJson(row)];
    } catch (error) {
      // A missing or renamed embed must not empty the shelf. The plain depot
      // query still renders every card, just without the refill price, the
      // delivery fee and the distance until the schema catches up.
      debugPrint('GazDirect: storefront details unavailable ($error)');
      final depots = await approved(city: city);
      return [for (final depot in depots) DepotListing(depot: depot)];
    }
  }

  @override
  Future<Distributor?> mine() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return null;
    final rows = await _client
        .from('distributors')
        .select(_depotSelect)
        .eq('owner_user_id', uid)
        .limit(1);
    if (rows.isEmpty) return null;
    return Distributor.fromJson(rows.first);
  }

  @override
  Future<DistributorRegistration> apply(
    DistributorApplication application,
    DistributorSetup setup,
  ) async {
    final name = application.businessName.trim();
    final phone = PaymentPhone.normalize(application.phone);
    final city = normalizeCity(application.city);
    if (name.length < 2 ||
        city.length < 2 ||
        application.neighborhood.trim().isEmpty ||
        !PaymentPhone.isCameroonNumber(phone) ||
        !setup.isReady) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    // The tax ID is optional: a blank field is sent as null, not as ''.
    final registration = application.registrationNumber.trim();
    try {
      // One function writes the profile, the cylinders, the equipment and the
      // zones in a single transaction, so a half-set-up depot never exists.
      final row = await _authed.rpc<Map<String, dynamic>>(
        'register_distributor',
        params: {
          'p_profile': {
            'business_name': name,
            'city': city,
            'neighborhood': application.neighborhood.trim(),
            'depot_address': application.depotAddress.trim(),
            'phone': '+237$phone',
            'registration_number': registration.isEmpty ? null : registration,
            'latitude': application.latitude,
            'longitude': application.longitude,
          },
          'p_products': [
            for (final cylinder in setup.cylinders) cylinder.toJson(),
          ],
          'p_shop_items': [
            for (final item in setup.shopItems)
              {
                'name_en': item.nameEn,
                'name_fr': item.nameFr,
                'category': item.category,
                'price_fcfa': item.priceFcfa,
                'stock_qty': item.stockQty,
              },
          ],
          'p_zones': [
            for (final zone in setup.zones)
              {
                'neighborhood': zone.neighborhood,
                'delivery_fee_fcfa': zone.feeFcfa,
                'latitude': zone.latitude,
                'longitude': zone.longitude,
              },
          ],
        },
      );
      final depot = Distributor.fromJson(
        Map<String, dynamic>.from(row['depot'] as Map),
      );
      final ids = row['shop_item_ids'];
      return DistributorRegistration(
        depot: depot,
        shopItemIds: [
          for (final id in (ids is List ? ids : const []))
            if (id is String) id,
        ],
      );
    } on PostgrestException catch (error) {
      _refuseApplication(error);
    } catch (error) {
      debugPrint('GazDirect: distributor registration failed ($error)');
      throw const DistributorException(DistributorFailure.unavailable);
    }
  }

  static Never _refuseApplication(PostgrestException error) {
    debugPrint('GazDirect: distributor application refused (${error.code})');
    throw DistributorException(switch (error.code) {
      '23505' => DistributorFailure.alreadyRegistered,
      '42501' => DistributorFailure.notSignedIn,
      '22000' || '23514' => DistributorFailure.invalid,
      _ => DistributorFailure.unavailable,
    });
  }

  @override
  Future<Distributor> updateProfile({
    required String id,
    required String businessName,
    required String neighborhood,
    required String depotAddress,
    required String phone,
    required List<String> brandsCarried,
    double? latitude,
    double? longitude,
  }) async {
    final digits = PaymentPhone.normalize(phone);
    if (businessName.trim().length < 2 ||
        !PaymentPhone.isCameroonNumber(digits)) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    return _writeDistributor(id, {
      'business_name': businessName.trim(),
      'neighborhood': neighborhood.trim(),
      'depot_address': depotAddress.trim(),
      'phone': '+237$digits',
      'brands_carried': brandsCarried,
      // A corrected pin replaces the stored one; without a pair the existing
      // coordinates stay, so an edit of the name never drops the depot's spot.
      if (latitude != null && longitude != null) ...{
        'latitude': latitude,
        'longitude': longitude,
      },
    });
  }

  @override
  Future<Distributor> setOpen(String id, bool isOpen) =>
      _writeDistributor(id, {'is_open': isOpen});

  Future<Distributor> _writeDistributor(
    String id,
    Map<String, dynamic> patch,
  ) async {
    try {
      final row = await _client
          .from('distributors')
          .update(patch)
          .eq('id', id)
          .select(_depotSelect)
          .single();
      return Distributor.fromJson(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<Order>> orders(String distributorId) async {
    try {
      final rows = await _client
          .from('orders')
          .select(dispatchOrderSelect)
          .eq('distributor_id', distributorId)
          .order('created_at', ascending: false)
          .limit(100);
      return [for (final row in rows) orderFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<GasProduct>> products(String distributorId) async {
    try {
      final rows = await _client
          .from('gas_products')
          .select()
          .eq('distributor_id', distributorId)
          .order('sort_order', ascending: true);
      return [for (final row in rows) gasProductFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<ShopItem>> shopItems(String distributorId) async {
    try {
      final rows = await _client
          .from('shop_items')
          .select()
          .eq('distributor_id', distributorId)
          .order('sort_order', ascending: true);
      return [for (final row in rows) ShopItem.fromJson(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<DeliveryZone>> zones(String distributorId) async {
    try {
      final rows = await _client
          .from('delivery_zones')
          .select()
          .eq('distributor_id', distributorId)
          .order('neighborhood', ascending: true);
      return [for (final row in rows) deliveryZoneFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<Rider>> riders(String distributorId) async {
    try {
      final rows = await _client
          .from('riders')
          .select()
          .eq('distributor_id', distributorId)
          .order('full_name', ascending: true);
      return [for (final row in rows) riderFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<DistributorEarnings> earnings() async {
    try {
      final result = await _client.rpc('distributor_earnings');
      if (result is! List || result.isEmpty) {
        return DistributorEarnings.empty;
      }
      return DistributorEarnings.fromJson(
        Map<String, dynamic>.from(result.first as Map),
      );
    } catch (error) {
      debugPrint('GazDirect: distributor earnings failed ($error)');
      return DistributorEarnings.empty;
    }
  }

  @override
  Future<CashReconciliation> cashDay(
    String distributorId, {
    DateTime? day,
  }) async {
    try {
      // "Today" is the server's Douala day; a day the user picked is already a
      // calendar date, so it needs no conversion.
      final target = day == null
          ? await serverBusinessDay(_client)
          : cashDayOf(day);
      final depot = await mine();
      final roster = await riders(distributorId);
      final orderRows = await _deliveredOn(distributorId, target);
      final rows = await _client
          .from('cash_handovers')
          .select(_handoverSelect)
          .eq('distributor_id', distributorId)
          .eq('business_date', cashDateKey(target));
      return CashReconciliation.forDay(
        day: target,
        riders: roster,
        orders: orderRows,
        handovers: [
          for (final row in rows)
            CashHandover.fromJson(Map<String, dynamic>.from(row)),
        ],
        distributorId: distributorId,
        depotNames: {if (depot != null) distributorId: depot.businessName},
      );
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  }) async {
    final trimmed = reason.trim();
    if (amountFcfa < 0 || trimmed.length < 4) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    try {
      // The function returns the receipt with its deltas applied; the caller
      // reloads the day, so the model is never built from that other shape.
      await _client.rpc(
        'adjust_cash_handover',
        params: {
          'p_handover_id': handoverId,
          'p_amount_fcfa': amountFcfa,
          'p_reason': trimmed,
        },
      );
    } on PostgrestException catch (error) {
      debugPrint('GazDirect: cash correction refused (${error.code})');
      throw DistributorException(switch (error.code) {
        '42501' => DistributorFailure.forbidden,
        '22023' || 'P0002' => DistributorFailure.invalid,
        _ => DistributorFailure.unavailable,
      });
    } catch (error) {
      debugPrint('GazDirect: cash correction failed ($error)');
      throw const DistributorException(DistributorFailure.unavailable);
    }
  }

  @override
  Future<List<OpenCashDay>> openCashDays(
    String distributorId, {
    int days = 14,
  }) async {
    try {
      final result = await _client.rpc(
        'open_cash_days',
        params: {'p_distributor_id': distributorId, 'p_days': days},
      );
      if (result is! List) return const [];
      return [
        for (final row in result)
          if (row is Map) OpenCashDay.fromJson(Map<String, dynamic>.from(row)),
      ];
    } catch (error) {
      // The backlog is an aid beside the day's report, which must still load on
      // a database that has not run its migration yet.
      debugPrint('GazDirect: open cash days failed ($error)');
      return const [];
    }
  }

  /// The depot's orders delivered on [day]'s calendar day in Douala. Due is
  /// read by delivery time, so an order placed the day before and delivered
  /// today is part of today's handover rather than yesterday's settled one.
  ///
  /// The window is the Douala day, not the phone's midnight: the two differ by
  /// an hour, which is the hour the depot used to lose.
  ///
  /// The delivered-cash filters are part of the query, not a pass over the
  /// result: a busy day's report should carry the cash orders it reconciles,
  /// not every order the depot delivered.
  Future<List<Order>> _deliveredOn(String distributorId, DateTime day) async {
    final window = businessDayWindow(day);
    final rows = await _client
        .from('orders')
        .select(dispatchOrderSelect)
        .eq('distributor_id', distributorId)
        .eq('order_status', OrderStatus.delivered.id)
        .inFilter('payment_method', kCashPaymentMethodIds)
        .gte('delivered_at', window.start.toIso8601String())
        .lt('delivered_at', window.end.toIso8601String())
        .order('delivered_at', ascending: true);
    return [for (final row in rows) orderFromRow(row)];
  }

  @override
  Future<GasProduct> saveProduct({
    String? id,
    required String distributorId,
    required String brand,
    required double sizeKg,
    required int priceFcfa,
    required bool isAvailable,
    int sortOrder = 100,
  }) async {
    if (brand.trim().isEmpty || sizeKg <= 0 || priceFcfa <= 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final payload = <String, dynamic>{
      'distributor_id': distributorId,
      'brand': brand.trim(),
      'weight_kg': sizeKg,
      'refill_price_fcfa': priceFcfa,
      'accent_hex': _brandAccent(brand),
      'is_available': isAvailable,
      'sort_order': sortOrder,
    };
    try {
      final row = id == null
          ? await _client.from('gas_products').insert(payload).select().single()
          : await _client
                .from('gas_products')
                .update(payload)
                .eq('id', id)
                .select()
                .single();
      return gasProductFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<ShopItem> saveShopItem({
    String? id,
    required String distributorId,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    List<String>? imageUrls,
    int sortOrder = 0,
  }) async {
    if (nameEn.trim().isEmpty || nameFr.trim().isEmpty || priceFcfa <= 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final photos = imageUrls == null ? null : shopPhotoUrls(imageUrls);
    final hero = photos != null
        ? (photos.isEmpty ? null : photos.first)
        : ((imageUrl ?? '').trim().isEmpty ? null : imageUrl!.trim());
    final payload = <String, dynamic>{
      'distributor_id': distributorId,
      'name_en': nameEn.trim(),
      'name_fr': nameFr.trim(),
      'category': category,
      'price_fcfa': priceFcfa,
      'stock_qty': stockQty,
      'is_available': isAvailable,
      if (photos != null) ...{
        'image_url': hero,
        'image_urls': photos,
      } else if (imageUrl != null)
        'image_url': hero,
      'sort_order': sortOrder,
    };
    try {
      final row = id == null
          ? await _client.from('shop_items').insert(payload).select().single()
          : await _client
                .from('shop_items')
                .update(payload)
                .eq('id', id)
                .select()
                .single();
      return ShopItem.fromJson(row);
    } on PostgrestException catch (error) {
      // A build that reaches production before the gallery migration still
      // saves the hero photo rather than failing the whole item.
      if (payload.containsKey('image_urls') && _missingGalleryColumn(error)) {
        try {
          final row = await _writeShopItem(
            id,
            Map<String, dynamic>.from(payload)..remove('image_urls'),
          );
          return ShopItem.fromJson(row);
        } catch (retryError) {
          _fail(retryError);
        }
      }
      _fail(error);
    } catch (error) {
      _fail(error);
    }
  }

  Future<Map<String, dynamic>> _writeShopItem(
    String? id,
    Map<String, dynamic> payload,
  ) async {
    final row = id == null
        ? await _client.from('shop_items').insert(payload).select().single()
        : await _client
              .from('shop_items')
              .update(payload)
              .eq('id', id)
              .select()
              .single();
    return row;
  }

  /// True when PostgREST refused `image_urls` because this database has not run
  /// the gallery migration.
  static bool _missingGalleryColumn(PostgrestException error) =>
      (error.code == 'PGRST204' || error.code == '42703') &&
      error.message.contains('image_urls');

  @override
  Future<void> deleteShopImage({
    required String distributorId,
    required String imageUrl,
  }) async {
    final folder = distributorId.trim();
    if (folder.isEmpty) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final path = shopImagePathFromUrl(imageUrl);
    if (path == null) return;
    // The folder prefix and the storage DELETE policy both keep a depot inside
    // its own `<distributor_id>/` folder.
    if (!path.startsWith('$folder/')) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    try {
      await _client.storage.from(kShopImagesBucket).remove([path]);
    } catch (error) {
      debugPrint('GazDirect: distributor photo delete failed ($error)');
      throw const DistributorException(DistributorFailure.unavailable);
    }
  }

  @override
  Future<String> uploadShopImage({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  }) async {
    final folder = distributorId.trim();
    if (folder.isEmpty) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    if (bytes.isEmpty || bytes.length > kShopImageMaxBytes) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final storage = _client.storage.from(kShopImagesBucket);
    final contentType = shopImageContentType(bytes);
    final rawName = fileName.trim();
    final dot = rawName.lastIndexOf('.');
    final stem = dot > 0 ? rawName.substring(0, dot) : rawName;
    final cleaned = stem
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final slug = cleaned.isEmpty
        ? 'shop-item'
        : (cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned);
    // `<distributor_id>/…` is the path the bucket policies check: a depot may
    // only write inside the folder of the approved depot it owns.
    final path =
        '$folder/${DateTime.now().millisecondsSinceEpoch}-$slug.'
        '${shopImageExtension(contentType)}';
    try {
      await storage.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          contentType: contentType,
          cacheControl: '3600',
          upsert: false,
        ),
      );
      return storage.getPublicUrl(path);
    } catch (error) {
      debugPrint('GazDirect: distributor photo upload failed ($error)');
      throw const DistributorException(DistributorFailure.unavailable);
    }
  }

  @override
  Future<String> uploadDepotPhoto({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  }) async {
    final folder = distributorId.trim();
    if (folder.isEmpty) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    if (bytes.isEmpty || bytes.length > kDepotPhotoMaxBytes) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final storage = _client.storage.from(kDepotImagesBucket);
    final contentType = shopImageContentType(bytes);
    final path =
        '$folder/${DateTime.now().millisecondsSinceEpoch}-depot.'
        '${shopImageExtension(contentType)}';
    try {
      await storage.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          contentType: contentType,
          cacheControl: '3600',
          upsert: false,
        ),
      );
      return storage.getPublicUrl(path);
    } catch (error) {
      debugPrint('GazDirect: depot photo upload failed ($error)');
      throw const DistributorException(DistributorFailure.unavailable);
    }
  }

  @override
  Future<void> deleteDepotPhoto({
    required String distributorId,
    required String imageUrl,
  }) async {
    final folder = distributorId.trim();
    if (folder.isEmpty) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final path = shopImagePathFromUrl(imageUrl, bucket: kDepotImagesBucket);
    if (path == null) return;
    if (!path.startsWith('$folder/')) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    try {
      await _client.storage.from(kDepotImagesBucket).remove([path]);
    } catch (error) {
      debugPrint('GazDirect: depot photo delete failed ($error)');
      throw const DistributorException(DistributorFailure.unavailable);
    }
  }

  @override
  Future<Distributor> setLogo(String id, String? url) =>
      _writeDistributor(id, {'logo_url': url});

  @override
  Future<DeliveryZone> saveZone({
    String? id,
    required String distributorId,
    required String city,
    required String neighborhood,
    required int feeFcfa,
  }) async {
    if (neighborhood.trim().isEmpty || feeFcfa < 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final payload = <String, dynamic>{
      'distributor_id': distributorId,
      'city': city,
      'neighborhood': neighborhood.trim(),
      'delivery_fee_fcfa': feeFcfa,
    };
    try {
      final row = id == null
          ? await _client
                .from('delivery_zones')
                .insert(payload)
                .select()
                .single()
          : await _client
                .from('delivery_zones')
                .update(payload)
                .eq('id', id)
                .select()
                .single();
      return deliveryZoneFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> deleteZone(String id) async {
    try {
      await _client.from('delivery_zones').delete().eq('id', id);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<Rider> saveRider({
    String? id,
    required String distributorId,
    required String name,
    required String phone,
    required String plate,
    required String city,
    String vehicleType = 'motorbike',
    String? idNumber,
    bool usesApp = true,
    bool isOnline = false,
    RiderApproval approvalStatus = RiderApproval.approved,
  }) async {
    final digits = PaymentPhone.normalize(phone);
    final trimmedPlate = plate.trim().toUpperCase();
    if (name.trim().length < 2 ||
        !PaymentPhone.isCameroonNumber(digits) ||
        trimmedPlate.isEmpty) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final payload = <String, dynamic>{
      'distributor_id': distributorId,
      'full_name': name.trim(),
      'phone': '+237$digits',
      'bike_plate': trimmedPlate,
      'plate_number': trimmedPlate,
      'city': city,
      'vehicle_type': vehicleType,
      'id_number': ?idNumber?.trim(),
      'is_online': isOnline,
      'uses_app': usesApp,
      'approval_status': approvalStatus.id,
    };
    try {
      final row = id == null
          ? await _client.from('riders').insert(payload).select().single()
          : await _client
                .from('riders')
                .update(payload)
                .eq('id', id)
                .select()
                .single();
      return riderFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<Rider> setRiderApproval(String id, RiderApproval approval) async {
    try {
      final row = await _client
          .from('riders')
          .update({
            'approval_status': approval.id,
            if (!approval.isApproved) 'is_online': false,
          })
          .eq('id', id)
          .select()
          .single();
      return riderFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async {
    try {
      final row = await _client
          .from('orders')
          .update({
            'rider_id': rider.id,
            'is_tracked': isTracked ?? rider.usesApp,
          })
          .eq('id', order.id)
          .select(dispatchOrderSelect)
          .single();
      return orderFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<Order> advanceOrder(Order order) async {
    final next = order.status.next;
    if (next == null) {
      throw const DistributorException(DistributorFailure.rejected);
    }
    return _step(order, next);
  }

  @override
  Future<Order> completeOrder(Order order) async {
    var next = order;
    for (final status in const [OrderStatus.arrived, OrderStatus.delivered]) {
      if (next.status.step >= status.step) continue;
      next = await _step(next, status);
    }
    return next;
  }

  @override
  Future<Order> acceptOrder(Order order) =>
      _answerOrder('accept_depot_order', {'p_order_id': order.id}, order);

  @override
  Future<Order> declineOrder(
    Order order, {
    required DepotDeclineReason reason,
    String note = '',
  }) {
    final written = note.trim();
    return _answerOrder('decline_depot_order', {
      'p_order_id': order.id,
      'p_code': reason.code,
      'p_note': written.isEmpty ? null : written,
    }, order);
  }

  /// Answers an incoming order through the atomic RPC, then re-reads the row so
  /// the portal shows the stored status and reason rather than a guess.
  Future<Order> _answerOrder(
    String rpc,
    Map<String, Object?> params,
    Order order,
  ) async {
    try {
      await _client.rpc(rpc, params: params);
      final row = await _client
          .from('orders')
          .select(dispatchOrderSelect)
          .eq('id', order.id)
          .single();
      return orderFromRow(row);
    } on PostgrestException catch (error) {
      throw DistributorException(switch (error.code) {
        '22000' || '23514' || 'P0001' => DistributorFailure.rejected,
        '42501' => DistributorFailure.forbidden,
        _ => DistributorFailure.unavailable,
      });
    } catch (error) {
      _fail(error);
    }
  }

  Future<Order> _step(Order order, OrderStatus target) async {
    try {
      final row = await _client
          .from('orders')
          .update({'order_status': target.id})
          .eq('id', order.id)
          .select(dispatchOrderSelect)
          .single();
      return orderFromRow(row);
    } on PostgrestException catch (error) {
      throw DistributorException(switch (error.code) {
        '22000' || '23514' || 'P0001' => DistributorFailure.rejected,
        '42501' => DistributorFailure.forbidden,
        _ => DistributorFailure.unavailable,
      });
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<Distributor>> all() async {
    try {
      final rows = await _client
          .from('distributors')
          .select(_depotSelect)
          .order('created_at', ascending: true);
      return [for (final row in rows) Distributor.fromJson(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<Distributor> setApproval(String id, DistributorApproval status) =>
      _writeDistributor(id, {'approval_status': status.id});

  @override
  Future<Distributor> setCommission(String id, double rate) {
    if (rate < 0 || rate > 0.5) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    return _writeDistributor(id, {'commission_rate': rate});
  }

  @override
  Future<Distributor> setFeatured(
    String id, {
    required bool featured,
    String? tagline,
  }) {
    final trimmed = tagline?.trim() ?? '';
    return _writeDistributor(id, {
      'is_featured': featured,
      'featured_tagline': trimmed.isEmpty ? null : trimmed,
    });
  }

  @override
  Future<Map<String, String>> ownerEmails() async {
    try {
      final result = await _client.rpc('admin_distributor_owner_emails');
      if (result is! List) return const {};
      final emails = <String, String>{};
      for (final row in result) {
        if (row is! Map) continue;
        final id = row['distributor_id'];
        final email = row['email'];
        if (id is String && email is String && email.isNotEmpty) {
          emails[id] = email;
        }
      }
      return emails;
    } catch (error) {
      // A database without the helper still opens the details sheet, without
      // the owner's email.
      debugPrint('GazDirect: owner emails unavailable ($error)');
      return const {};
    }
  }

  @override
  Future<List<PlatformAnalyticsRow>> analytics() async {
    try {
      final result = await _client.rpc('platform_analytics');
      if (result is! List) return const [];
      return [
        for (final row in result)
          if (row is Map)
            PlatformAnalyticsRow.fromJson(Map<String, dynamic>.from(row)),
      ];
    } catch (error) {
      _fail(error);
    }
  }

  static String _brandAccent(String brand) => switch (brand.toLowerCase()) {
    'total' => '#E23A2E',
    'sctm' => '#B0202F',
    'bocom' => '#12A150',
    _ => '#1C6DD0',
  };

  static Never _fail(Object error) {
    if (error is DistributorException) throw error;
    if (error is PostgrestException) {
      switch (error.code) {
        case '23505':
          throw const DistributorException(
            DistributorFailure.alreadyRegistered,
          );
        case '42501':
          throw const DistributorException(DistributorFailure.forbidden);
        case '22000':
        case '23514':
        case 'P0001':
          throw const DistributorException(DistributorFailure.rejected);
      }
    }
    debugPrint('GazDirect: distributor call failed ($error)');
    throw const DistributorException(DistributorFailure.unavailable);
  }
}

/// Release fallback when Supabase never initialised.
class UnavailableDistributorGateway implements DistributorGateway {
  const UnavailableDistributorGateway();

  Never _offline() =>
      throw const DistributorException(DistributorFailure.unavailable);

  @override
  Future<List<Distributor>> approved({String? city}) async => _offline();

  @override
  Future<List<DepotListing>> listings({String? city}) async => _offline();

  @override
  Future<Distributor?> mine() async => null;

  @override
  Future<DistributorRegistration> apply(
    DistributorApplication application,
    DistributorSetup setup,
  ) async => _offline();

  @override
  Future<Distributor> updateProfile({
    required String id,
    required String businessName,
    required String neighborhood,
    required String depotAddress,
    required String phone,
    required List<String> brandsCarried,
    double? latitude,
    double? longitude,
  }) async => _offline();

  @override
  Future<Distributor> setOpen(String id, bool isOpen) async => _offline();

  @override
  Future<List<Order>> orders(String distributorId) async => _offline();

  @override
  Future<List<GasProduct>> products(String distributorId) async => _offline();

  @override
  Future<List<ShopItem>> shopItems(String distributorId) async => _offline();

  @override
  Future<List<DeliveryZone>> zones(String distributorId) async => _offline();

  @override
  Future<List<Rider>> riders(String distributorId) async => _offline();

  @override
  Future<DistributorEarnings> earnings() async => _offline();

  @override
  Future<CashReconciliation> cashDay(
    String distributorId, {
    DateTime? day,
  }) async => _offline();

  @override
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  }) async => _offline();

  @override
  Future<GasProduct> saveProduct({
    String? id,
    required String distributorId,
    required String brand,
    required double sizeKg,
    required int priceFcfa,
    required bool isAvailable,
    int sortOrder = 100,
  }) async => _offline();

  @override
  Future<ShopItem> saveShopItem({
    String? id,
    required String distributorId,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    List<String>? imageUrls,
    int sortOrder = 0,
  }) async => _offline();

  @override
  Future<String> uploadShopImage({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  }) async => _offline();

  @override
  Future<void> deleteShopImage({
    required String distributorId,
    required String imageUrl,
  }) async => _offline();

  @override
  Future<String> uploadDepotPhoto({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  }) async => _offline();

  @override
  Future<void> deleteDepotPhoto({
    required String distributorId,
    required String imageUrl,
  }) async => _offline();

  @override
  Future<Distributor> setLogo(String id, String? url) async => _offline();

  @override
  Future<DeliveryZone> saveZone({
    String? id,
    required String distributorId,
    required String city,
    required String neighborhood,
    required int feeFcfa,
  }) async => _offline();

  @override
  Future<void> deleteZone(String id) async => _offline();

  @override
  Future<List<OpenCashDay>> openCashDays(
    String distributorId, {
    int days = 14,
  }) async => _offline();

  @override
  Future<Rider> saveRider({
    String? id,
    required String distributorId,
    required String name,
    required String phone,
    required String plate,
    required String city,
    String vehicleType = 'motorbike',
    String? idNumber,
    bool usesApp = true,
    bool isOnline = false,
    RiderApproval approvalStatus = RiderApproval.approved,
  }) async => _offline();

  @override
  Future<Rider> setRiderApproval(String id, RiderApproval approval) async =>
      _offline();

  @override
  Future<Order> assignRider(
    Order order,
    Rider rider, {
    bool? isTracked,
  }) async => _offline();

  @override
  Future<Order> advanceOrder(Order order) async => _offline();

  @override
  Future<Order> completeOrder(Order order) async => _offline();

  @override
  Future<Order> acceptOrder(Order order) async => _offline();

  @override
  Future<Order> declineOrder(
    Order order, {
    required DepotDeclineReason reason,
    String note = '',
  }) async => _offline();

  @override
  Future<List<Distributor>> all() async => _offline();

  @override
  Future<Distributor> setApproval(
    String id,
    DistributorApproval status,
  ) async => _offline();

  @override
  Future<Distributor> setCommission(String id, double rate) async => _offline();

  @override
  Future<Distributor> setFeatured(
    String id, {
    required bool featured,
    String? tagline,
  }) async => _offline();

  @override
  Future<Map<String, String>> ownerEmails() async => const {};

  @override
  Future<List<PlatformAnalyticsRow>> analytics() async => _offline();
}

// ---------------------------------------------------------------------------
// Demo / test backend
// ---------------------------------------------------------------------------

const String kMockOwnerId = 'mock-distributor-owner';

/// In-memory marketplace used by debug builds and tests.
///
/// It mirrors the tenant rules that matter to the UI: one depot per owner, an
/// owner can only touch their own rows, and a pending depot has no portal.
class MockDistributorGateway implements DistributorGateway {
  MockDistributorGateway({
    List<Distributor>? distributors,
    List<Order>? orders,
    List<GasProduct>? products,
    List<ShopItem>? shopItems,
    List<DeliveryZone>? zones,
    List<Rider>? riders,
    List<CashHandover>? handovers,
    Map<String, String>? ownerEmailsByDepot,
    this.ownerDistributorId = 'dep-buea',
    this.isPlatformAdmin = true,
    this.earningsSummary,
  }) : _ownerEmails = Map.of(ownerEmailsByDepot ?? const {}),
       _orders = List.of(orders ?? const <Order>[]),
       _handovers = List.of(handovers ?? const <CashHandover>[]),
       _distributors = List.of(distributors ?? demoDistributors()),
       _products = List.of(
         products ??
             [
               for (final depot in demoDistributors())
                 ...demoProductsFor(depot),
             ],
       ),
       _shopItems = List.of(
         shopItems ??
             [
               for (final depot in demoDistributors())
                 ...demoShopItemsFor(depot),
             ],
       ),
       _zones = List.of(
         zones ??
             [for (final depot in demoDistributors()) ...demoZonesFor(depot)],
       ),
       _riders = List.of(riders ?? const <Rider>[]);

  /// The depot this session's owner runs, if any (mirrors the DB helper).
  String? ownerDistributorId;
  final bool isPlatformAdmin;
  final DistributorEarnings? earningsSummary;
  final List<Order> _orders;
  final List<CashHandover> _handovers;
  final List<Distributor> _distributors;
  final List<GasProduct> _products;
  final List<ShopItem> _shopItems;
  final List<DeliveryZone> _zones;
  final List<Rider> _riders;
  final Map<String, String> _ownerEmails;
  int _seq = 1;

  /// Public photo URLs the mock handed out, in upload order.
  final List<String> uploadedShopImages = [];

  /// Public photo URLs the mock removed, in deletion order.
  final List<String> deletedShopImages = [];

  /// Depot shop-front URLs the mock handed out, in upload order.
  final List<String> uploadedDepotPhotos = [];

  /// Depot shop-front URLs the mock removed, in deletion order.
  final List<String> deletedDepotPhotos = [];

  Distributor? _find(String id) {
    for (final depot in _distributors) {
      if (depot.id == id) return depot;
    }
    return null;
  }

  /// Mirrors `app_private.my_distributor_id()`: an approved depot of my own.
  Distributor? get _myApproved {
    final id = ownerDistributorId;
    if (id == null) return null;
    final depot = _find(id);
    return depot != null && depot.isApproved ? depot : null;
  }

  Distributor _requireOwn(String distributorId) {
    final depot = _find(distributorId);
    if (depot == null || depot.id != ownerDistributorId) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    return depot;
  }

  Distributor _requireApprovedOwn(String distributorId) {
    _requireOwn(distributorId);
    final depot = _find(distributorId)!;
    if (!depot.isApproved) {
      throw const DistributorException(DistributorFailure.notApproved);
    }
    return depot;
  }

  @override
  Future<List<Distributor>> approved({String? city}) async => [
    for (final depot in _distributors)
      if (depot.isApproved && (city == null || depot.city == city)) depot,
  ];

  @override
  Future<List<DepotListing>> listings({String? city}) async => [
    for (final depot in _distributors)
      if (depot.isApproved && (city == null || depot.city == city))
                    DepotListing(
              depot: depot,
              fromPriceFcfa: _cheapestRefill(depot.id),
              deliveryFeeFcfa: _cheapestFee(depot.id),
              // The pinned spot is the depot itself, so it ranks before the
              // zones it serves, exactly like the Supabase listing.
              points: [
                if (depot.hasPin &&
                    (depot.latitude != 0 || depot.longitude != 0))
                  (
                    latitude: depot.latitude!,
                    longitude: depot.longitude!,
                  ),
                ..._zonePoints(depot.id),
              ],
            ),
  ];

  int? _cheapestRefill(String distributorId) {
    int? cheapest;
    for (final product in _products) {
      if (product.distributorId != distributorId || !product.isAvailable) {
        continue;
      }
      if (cheapest == null || product.priceFcfa < cheapest) {
        cheapest = product.priceFcfa;
      }
    }
    return cheapest;
  }

  int? _cheapestFee(String distributorId) {
    int? cheapest;
    for (final zone in _zones) {
      if (zone.distributorId != distributorId) continue;
      if (cheapest == null || zone.feeFcfa < cheapest) cheapest = zone.feeFcfa;
    }
    return cheapest;
  }

  List<DepotPoint> _zonePoints(String distributorId) => [
    for (final zone in _zones)
      if (zone.distributorId == distributorId &&
          (zone.latitude != 0 || zone.longitude != 0))
        (latitude: zone.latitude, longitude: zone.longitude),
  ];

  @override
  Future<Distributor?> mine() async {
    final id = ownerDistributorId;
    return id == null ? null : _find(id);
  }

  @override
  Future<DistributorRegistration> apply(
    DistributorApplication application,
    DistributorSetup setup,
  ) async {
    if (ownerDistributorId != null) {
      throw const DistributorException(DistributorFailure.alreadyRegistered);
    }
    final digits = PaymentPhone.normalize(application.phone);
    if (application.businessName.trim().length < 2 ||
        normalizeCity(application.city).length < 2 ||
        !PaymentPhone.isCameroonNumber(digits) ||
        !setup.isReady) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final depot = Distributor(
      id: 'dep-new-${_seq++}',
      ownerUserId: kMockOwnerId,
      businessName: application.businessName.trim(),
      city: normalizeCity(application.city),
      neighborhood: application.neighborhood.trim(),
      depotAddress: application.depotAddress.trim(),
      phone: '+237$digits',
      registrationNumber: application.registrationNumber.trim().isEmpty
          ? null
          : application.registrationNumber.trim(),
      latitude: application.latitude,
      longitude: application.longitude,
      brandsCarried: [for (final cylinder in setup.cylinders) cylinder.brand],
      createdAt: DateTime.now(),
    );
    _distributors.add(depot);
    ownerDistributorId = depot.id;
    // The catalogue and zones land with the depot, like the one transaction
    // the database runs on registration.
    _products.addAll([
      for (final cylinder in setup.cylinders)
        GasProduct(
          id: 'gas-new-${_seq++}',
          brand: cylinder.brand,
          sizeKg: cylinder.sizeKg,
          priceFcfa: cylinder.refillPriceFcfa,
          newCylinderPriceFcfa: cylinder.newCylinderPriceFcfa,
          accentValue: 0xFF1C6DD0,
          cylinderValue: 0xFF1C6DD0,
          distributorId: depot.id,
        ),
    ]);
    final shopItemIds = <String>[];
    for (final item in setup.shopItems) {
      final id = 'shop-new-${_seq++}';
      shopItemIds.add(id);
      _shopItems.add(
        ShopItem(
          id: id,
          nameEn: item.nameEn,
          nameFr: item.nameFr,
          category: item.category,
          priceFcfa: item.priceFcfa,
          stockQty: item.stockQty,
          isAvailable: true,
          sortOrder: 0,
          distributorId: depot.id,
        ),
      );
    }
    _zones.addAll([
      for (final zone in setup.zones)
        DeliveryZone(
          id: 'zone-new-${_seq++}',
          name: '${zone.neighborhood}, ${depot.city}',
          feeFcfa: zone.feeFcfa,
          latitude: zone.latitude ?? depot.latitude ?? 0,
          longitude: zone.longitude ?? depot.longitude ?? 0,
          city: depot.city,
          distributorId: depot.id,
        ),
    ]);
    return DistributorRegistration(depot: depot, shopItemIds: shopItemIds);
  }

  @override
  Future<Distributor> updateProfile({
    required String id,
    required String businessName,
    required String neighborhood,
    required String depotAddress,
    required String phone,
    required List<String> brandsCarried,
    double? latitude,
    double? longitude,
  }) async {
    _replaceDistributor(
      id,
      (depot) => depot.copyWith(
        businessName: businessName.trim(),
        neighborhood: neighborhood.trim(),
        depotAddress: depotAddress.trim(),
        phone: phone.trim(),
        latitude: latitude,
        longitude: longitude,
        brandsCarried: brandsCarried,
      ),
    );
    return _find(id)!;
  }

  @override
  Future<Distributor> setOpen(String id, bool isOpen) async {
    _requireApprovedOwn(id);
    _replaceDistributor(id, (depot) => depot.copyWith(isOpen: isOpen));
    return _find(id)!;
  }

  void _replaceDistributor(
    String id,
    Distributor Function(Distributor) change,
  ) {
    _requireOwn(id);
    final index = _distributors.indexWhere((depot) => depot.id == id);
    _distributors[index] = change(_distributors[index]);
  }

  @override
  Future<List<Order>> orders(String distributorId) async {
    _requireOwn(distributorId);
    return [
      for (final order in _orders)
        if (order.distributorId == distributorId) order,
    ];
  }

  @override
  Future<List<GasProduct>> products(String distributorId) async => [
    for (final product in _products)
      if (product.distributorId == distributorId) product,
  ];

  @override
  Future<List<ShopItem>> shopItems(String distributorId) async => [
    for (final item in _shopItems)
      if (item.distributorId == distributorId) item,
  ];

  @override
  Future<List<DeliveryZone>> zones(String distributorId) async => [
    for (final zone in _zones)
      if (zone.distributorId == distributorId) zone,
  ];

  @override
  Future<List<Rider>> riders(String distributorId) async {
    _requireOwn(distributorId);
    return [
      for (final rider in _riders)
        if (rider.distributorId == distributorId) rider,
    ];
  }

  @override
  Future<DistributorEarnings> earnings() async {
    final summary = earningsSummary;
    if (summary != null) return summary;
    final depot = _myApproved;
    if (depot == null) return DistributorEarnings.empty;
    final delivered = [
      for (final order in _orders)
        if (order.distributorId == depot.id &&
            order.status == OrderStatus.delivered)
          order,
    ];
    final cash = delivered
        .where((order) => order.paymentMethod == PaymentMethod.cashOnDelivery)
        .fold(0, (sum, order) => sum + order.totalFcfa);
    final gmv = delivered.fold(0, (sum, order) => sum + order.totalFcfa);
    return DistributorEarnings(
      todayOrders: delivered.length,
      todayCashFcfa: cash,
      weekOrders: delivered.length,
      weekCashFcfa: cash,
      todayCommissionFcfa: (gmv * depot.commissionRate).round(),
      weekCommissionFcfa: (gmv * depot.commissionRate).round(),
      pendingOrders: _orders
          .where(
            (order) => order.distributorId == depot.id && order.status.isActive,
          )
          .length,
    );
  }

  @override
  Future<CashReconciliation> cashDay(
    String distributorId, {
    DateTime? day,
  }) async {
    final depot = _requireOwn(distributorId);
    final target = day == null ? businessDayOf(DateTime.now()) : cashDayOf(day);
    return CashReconciliation.forDay(
      day: target,
      riders: _riders,
      orders: _orders,
      handovers: _handovers,
      distributorId: distributorId,
      depotNames: {distributorId: depot.businessName},
    );
  }

  @override
  Future<List<OpenCashDay>> openCashDays(
    String distributorId, {
    int days = 14,
  }) async {
    _requireOwn(distributorId);
    return CashReconciliation.openDays(
      today: businessDayOf(DateTime.now()),
      riders: _riders,
      orders: _orders,
      handovers: _handovers,
      distributorId: distributorId,
      days: days,
    );
  }

  @override
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  }) async {
    final index = _handovers.indexWhere((row) => row.id == handoverId);
    if (index < 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final current = _handovers[index];
    var depotId = '';
    for (final rider in _riders) {
      if (rider.id == current.riderId) depotId = rider.distributorId;
    }
    final depot = _requireOwn(depotId);
    final corrected = current.corrected(
      amountFcfa,
      reason,
      by: depot.businessName,
    );
    if (corrected == null) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    _handovers[index] = corrected;
  }

  @override
  Future<GasProduct> saveProduct({
    String? id,
    required String distributorId,
    required String brand,
    required double sizeKg,
    required int priceFcfa,
    required bool isAvailable,
    int sortOrder = 100,
  }) async {
    _requireApprovedOwn(distributorId);
    if (brand.trim().isEmpty || sizeKg <= 0 || priceFcfa <= 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final index = id == null
        ? -1
        : _products.indexWhere((product) => product.id == id);
    if (id != null && index < 0) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    final product = GasProduct(
      id: id ?? 'gas-new-${_seq++}',
      brand: brand.trim(),
      sizeKg: sizeKg,
      priceFcfa: priceFcfa,
      accentValue: 0xFF1C6DD0,
      cylinderValue: 0xFF1C6DD0,
      isAvailable: isAvailable,
      distributorId: distributorId,
    );
    if (index >= 0) {
      _products[index] = product;
    } else {
      _products.add(product);
    }
    return product;
  }

  @override
  Future<ShopItem> saveShopItem({
    String? id,
    required String distributorId,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    List<String>? imageUrls,
    int sortOrder = 0,
  }) async {
    _requireApprovedOwn(distributorId);
    if (nameEn.trim().isEmpty || nameFr.trim().isEmpty || priceFcfa <= 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final index = id == null
        ? -1
        : _shopItems.indexWhere((item) => item.id == id);
    if (id != null && index < 0) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    final existing = index >= 0 ? _shopItems[index] : null;
    final previous = existing?.photoUrls ?? const <String>[];
    final List<String> photos;
    if (imageUrls != null) {
      photos = shopPhotoUrls(imageUrls);
    } else if (imageUrl == null) {
      // No photo argument at all: the stored gallery is untouched.
      photos = previous;
    } else {
      final hero = imageUrl.trim();
      // An empty URL clears the photos; a new one leads them.
      photos = hero.isEmpty ? const [] : shopPhotoUrls([hero, ...previous]);
    }
    final item = ShopItem(
      id: id ?? 'shop-new-${_seq++}',
      nameEn: nameEn.trim(),
      nameFr: nameFr.trim(),
      category: category,
      priceFcfa: priceFcfa,
      stockQty: stockQty,
      isAvailable: isAvailable,
      sortOrder: sortOrder == 0 ? (existing?.sortOrder ?? 0) : sortOrder,
      imageUrl: photos.isEmpty ? null : photos.first,
      imageUrls: photos,
      distributorId: distributorId,
    );
    if (index >= 0) {
      _shopItems[index] = item;
    } else {
      _shopItems.add(item);
    }
    return item;
  }

  @override
  Future<String> uploadShopImage({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  }) async {
    final depot = _requireApprovedOwn(distributorId);
    if (bytes.isEmpty || bytes.length > kShopImageMaxBytes) {
      throw const DistributorException(DistributorFailure.unavailable);
    }
    final extension = shopImageExtension(shopImageContentType(bytes));
    final url =
        'https://mock.supabase.co/storage/v1/object/public/'
        '$kShopImagesBucket/${depot.id}/${_seq++}-shop-item.$extension';
    uploadedShopImages.add(url);
    return url;
  }

  @override
  Future<void> deleteShopImage({
    required String distributorId,
    required String imageUrl,
  }) async {
    final depot = _requireApprovedOwn(distributorId);
    final path = shopImagePathFromUrl(imageUrl);
    if (path == null) return;
    if (!path.startsWith('${depot.id}/')) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    deletedShopImages.add(imageUrl);
  }

  @override
  Future<String> uploadDepotPhoto({
    required String distributorId,
    required Uint8List bytes,
    String fileName = '',
  }) async {
    // Any owner may upload, approved or not: the photo travels with the
    // application, exactly like the storage policy allows.
    final depot = _requireOwn(distributorId);
    if (bytes.isEmpty || bytes.length > kDepotPhotoMaxBytes) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final extension = shopImageExtension(shopImageContentType(bytes));
    final url =
        'https://mock.supabase.co/storage/v1/object/public/'
        '$kDepotImagesBucket/${depot.id}/${_seq++}-depot.$extension';
    uploadedDepotPhotos.add(url);
    return url;
  }

  @override
  Future<void> deleteDepotPhoto({
    required String distributorId,
    required String imageUrl,
  }) async {
    final depot = _requireOwn(distributorId);
    final path = shopImagePathFromUrl(imageUrl, bucket: kDepotImagesBucket);
    if (path == null) return;
    if (!path.startsWith('${depot.id}/')) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    deletedDepotPhotos.add(imageUrl);
  }

  @override
  Future<Distributor> setLogo(String id, String? url) async {
    final depot = _requireOwn(id);
    final index = _distributors.indexWhere((row) => row.id == depot.id);
    final updated = depot.copyWith(
      logoUrl: url,
      clearLogo: url == null || url.trim().isEmpty,
    );
    if (index >= 0) _distributors[index] = updated;
    return updated;
  }

  @override
  Future<DeliveryZone> saveZone({
    String? id,
    required String distributorId,
    required String city,
    required String neighborhood,
    required int feeFcfa,
  }) async {
    _requireApprovedOwn(distributorId);
    if (neighborhood.trim().isEmpty || feeFcfa < 0) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final index = id == null ? -1 : _zones.indexWhere((zone) => zone.id == id);
    if (id != null && index < 0) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    final zone = DeliveryZone(
      id: id ?? 'zone-new-${_seq++}',
      name: '${neighborhood.trim()}, $city',
      feeFcfa: feeFcfa,
      latitude: 4.148,
      longitude: 9.293,
      city: city,
      distributorId: distributorId,
    );
    if (index >= 0) {
      _zones[index] = zone;
    } else {
      _zones.add(zone);
    }
    return zone;
  }

  @override
  Future<void> deleteZone(String id) async {
    final index = _zones.indexWhere((zone) => zone.id == id);
    if (index < 0) return;
    _requireOwn(_zones[index].distributorId);
    _zones.removeAt(index);
  }

  @override
  Future<Rider> saveRider({
    String? id,
    required String distributorId,
    required String name,
    required String phone,
    required String plate,
    required String city,
    String vehicleType = 'motorbike',
    String? idNumber,
    bool usesApp = true,
    bool isOnline = false,
    RiderApproval approvalStatus = RiderApproval.approved,
  }) async {
    final depot = _requireOwn(distributorId);
    if (city != depot.city) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final digits = PaymentPhone.normalize(phone);
    if (name.trim().length < 2 ||
        !PaymentPhone.isCameroonNumber(digits) ||
        plate.trim().isEmpty) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    final index = id == null
        ? -1
        : _riders.indexWhere((rider) => rider.id == id);
    if (id != null && index < 0) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    final rider = Rider(
      id: id ?? 'rider-new-${_seq++}',
      name: name.trim(),
      bikePlate: plate.trim().toUpperCase(),
      phone: '+237$digits',
      userId: index >= 0 ? _riders[index].userId : null,
      city: city,
      vehicleType: vehicleType,
      idNumber: idNumber?.trim(),
      usesApp: usesApp,
      approvalStatus: approvalStatus,
      isOnline: isOnline,
      distributorId: distributorId,
    );
    if (index >= 0) {
      _riders[index] = rider;
    } else {
      _riders.add(rider);
    }
    return rider;
  }

  @override
  Future<Rider> setRiderApproval(String id, RiderApproval approval) async {
    final index = _riders.indexWhere((rider) => rider.id == id);
    if (index < 0) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    _requireOwn(_riders[index].distributorId);
    final updated = _riders[index].copyWith(
      approvalStatus: approval,
      isOnline: approval.isApproved ? null : false,
    );
    _riders[index] = updated;
    return updated;
  }

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async {
    if (rider.distributorId != order.distributorId) {
      throw const DistributorException(DistributorFailure.rejected);
    }
    _requireApprovedOwn(order.distributorId);
    return _replace(
      order.copyWith(
        rider: rider,
        riderId: rider.id,
        isTracked: isTracked ?? rider.usesApp,
      ),
    );
  }

  @override
  Future<Order> advanceOrder(Order order) async {
    _requireApprovedOwn(order.distributorId);
    final next = order.status.next;
    if (next == null) {
      throw const DistributorException(DistributorFailure.rejected);
    }
    return _replace(
      order.copyWith(
        status: next,
        rawStatus: next.id,
        deliveredAt: next == OrderStatus.delivered ? DateTime.now() : null,
        paymentStatus:
            next == OrderStatus.delivered &&
                order.paymentMethod == PaymentMethod.cashOnDelivery
            ? PaymentStatus.paid
            : null,
      ),
    );
  }

  @override
  Future<Order> completeOrder(Order order) async {
    // Walks the remaining journey steps, so an order taken straight from the
    // queue lands delivered exactly like the ops console closes it.
    var next = order;
    for (
      var step = 0;
      step < OrderStatus.journey.length && next.status.isActive;
      step++
    ) {
      next = await advanceOrder(next);
    }
    return next;
  }

  @override
  Future<Order> acceptOrder(Order order) async {
    _requireApprovedOwn(order.distributorId);
    if (!order.awaitingDepot) {
      throw const DistributorException(DistributorFailure.rejected);
    }
    return _replace(
      order.copyWith(status: OrderStatus.confirmed, rawStatus: 'confirmed'),
    );
  }

  @override
  Future<Order> declineOrder(
    Order order, {
    required DepotDeclineReason reason,
    String note = '',
  }) async {
    _requireApprovedOwn(order.distributorId);
    final written = note.trim();
    // Mirrors `decline_depot_order`: only a waiting order, and "other" needs
    // words the customer can actually read.
    if (!order.awaitingDepot ||
        (reason == DepotDeclineReason.other && written.length < 4)) {
      throw const DistributorException(DistributorFailure.rejected);
    }
    return _replace(
      order.copyWith(
        status: OrderStatus.cancelled,
        rawStatus: 'cancelled',
        declineCode: reason.code,
        declineNote: written,
        declinedAt: DateTime.now(),
      ),
    );
  }

  Order _replace(Order order) {
    final index = _orders.indexWhere((row) => row.id == order.id);
    if (index >= 0) {
      _orders[index] = order;
    } else {
      _orders.add(order);
    }
    return order;
  }

  @override
  Future<List<Distributor>> all() async => List.of(_distributors);

  @override
  Future<Distributor> setApproval(String id, DistributorApproval status) async {
    if (!isPlatformAdmin) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    _replaceAny(id, (depot) => depot.copyWith(approvalStatus: status));
    return _find(id)!;
  }

  @override
  Future<Distributor> setCommission(String id, double rate) async {
    if (!isPlatformAdmin) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    if (rate < 0 || rate > 0.5) {
      throw const DistributorException(DistributorFailure.invalid);
    }
    _replaceAny(id, (depot) => depot.copyWith(commissionRate: rate));
    return _find(id)!;
  }

  @override
  Future<Distributor> setFeatured(
    String id, {
    required bool featured,
    String? tagline,
  }) async {
    if (!isPlatformAdmin) {
      throw const DistributorException(DistributorFailure.forbidden);
    }
    final trimmed = tagline?.trim() ?? '';
    _replaceAny(
      id,
      (depot) => depot.copyWith(
        isFeatured: featured,
        featuredTagline: trimmed,
        clearFeaturedTagline: trimmed.isEmpty,
      ),
    );
    return _find(id)!;
  }

  @override
  Future<Map<String, String>> ownerEmails() async => Map.of(_ownerEmails);

  void _replaceAny(String id, Distributor Function(Distributor) change) {
    final index = _distributors.indexWhere((depot) => depot.id == id);
    if (index < 0) {
      throw const DistributorException(DistributorFailure.unavailable);
    }
    _distributors[index] = change(_distributors[index]);
  }

  @override
  Future<List<PlatformAnalyticsRow>> analytics() async {
    final perDepot = <PlatformAnalyticsRow>[
      for (final depot in _distributors)
        PlatformAnalyticsRow(
          scope: 'distributor',
          city: depot.city,
          distributorId: depot.id,
          businessName: depot.businessName,
          ordersCount: _orders
              .where(
                (order) =>
                    order.distributorId == depot.id &&
                    order.status != OrderStatus.cancelled,
              )
              .length,
          gmvFcfa: _orders
              .where(
                (order) =>
                    order.distributorId == depot.id &&
                    order.status != OrderStatus.cancelled,
              )
              .fold(0, (sum, order) => sum + order.totalFcfa),
          commissionFcfa:
              (_orders
                          .where(
                            (order) =>
                                order.distributorId == depot.id &&
                                order.status == OrderStatus.delivered,
                          )
                          .fold(0, (sum, order) => sum + order.totalFcfa) *
                      depot.commissionRate)
                  .round(),
        ),
    ];
    final cities = <String, List<PlatformAnalyticsRow>>{};
    for (final row in perDepot) {
      cities.putIfAbsent(row.city, () => []).add(row);
    }
    final cityRows = [
      for (final entry in cities.entries)
        PlatformAnalyticsRow(
          scope: 'city',
          city: entry.key,
          ordersCount: entry.value.fold(0, (sum, row) => sum + row.ordersCount),
          gmvFcfa: entry.value.fold(0, (sum, row) => sum + row.gmvFcfa),
          commissionFcfa: entry.value.fold(
            0,
            (sum, row) => sum + row.commissionFcfa,
          ),
        ),
    ];
    final platform = PlatformAnalyticsRow(
      scope: 'platform',
      city: 'All Cities',
      ordersCount: perDepot.fold(0, (sum, row) => sum + row.ordersCount),
      gmvFcfa: perDepot.fold(0, (sum, row) => sum + row.gmvFcfa),
      commissionFcfa: perDepot.fold(0, (sum, row) => sum + row.commissionFcfa),
    );
    return [platform, ...cityRows, ...perDepot];
  }
}

/// The four seeded depots the demo marketplace and tests share.
List<Distributor> demoDistributors() => const [
  Distributor(
    id: 'dep-buea',
    ownerUserId: kMockOwnerId,
    businessName: 'Molyko Gas Hub',
    city: 'Buea',
    neighborhood: 'Molyko',
    depotAddress: 'Molyko, opposite the University gate',
    phone: '+237677451821',
    brandsCarried: ['Tradex', 'Total', 'SCTM', 'Bocom'],
    approvalStatus: DistributorApproval.approved,
    rating: 4.9,
    ratingCount: 128,
  ),
  Distributor(
    id: 'dep-limbe',
    ownerUserId: 'mock-owner-limbe',
    businessName: 'Limbe Coastal Gas',
    city: 'Limbe',
    neighborhood: 'Mile 4',
    depotAddress: 'Mile 4, beside the market',
    phone: '+237677451822',
    brandsCarried: ['Tradex', 'Bocom'],
    approvalStatus: DistributorApproval.approved,
    rating: 4.6,
    ratingCount: 74,
  ),
  Distributor(
    id: 'dep-douala',
    ownerUserId: 'mock-owner-douala',
    businessName: 'Akwa Gas Point',
    city: 'Douala',
    neighborhood: 'Akwa',
    depotAddress: 'Akwa, boulevard de la Liberté',
    phone: '+237677451823',
    brandsCarried: ['Tradex', 'Total'],
    approvalStatus: DistributorApproval.approved,
    rating: 4.5,
    ratingCount: 51,
  ),
  Distributor(
    id: 'dep-yaounde',
    ownerUserId: 'mock-owner-yaounde',
    businessName: 'Bastos Energy',
    city: 'Yaoundé',
    neighborhood: 'Bastos',
    depotAddress: 'Bastos, near the Russian embassy',
    phone: '+237677451824',
    brandsCarried: ['Total', 'SCTM'],
    approvalStatus: DistributorApproval.approved,
    rating: 4.4,
    ratingCount: 23,
  ),
];

List<GasProduct> demoProductsFor(Distributor depot) => [
  for (final product in demoProducts)
    GasProduct(
      id: '${depot.id}-${product.id}',
      brand: product.brand,
      sizeKg: product.sizeKg,
      priceFcfa: product.priceFcfa,
      accentValue: product.accentValue,
      cylinderValue: product.cylinderValue,
      isAvailable: product.isAvailable,
      distributorId: depot.id,
    ),
];

List<ShopItem> demoShopItemsFor(Distributor depot) => [
  for (final item in demoShopItems)
    ShopItem(
      id: '${depot.id}-${item.id}',
      nameEn: item.nameEn,
      nameFr: item.nameFr,
      category: item.category,
      priceFcfa: item.priceFcfa,
      stockQty: item.stockQty,
      isAvailable: item.isAvailable,
      sortOrder: item.sortOrder,
      distributorId: depot.id,
    ),
];

/// Starter neighbourhoods per city, mirroring the seeded database zones.
List<DeliveryZone> demoZonesFor(Distributor depot) {
  final neighborhoods = switch (depot.city) {
    'Limbe' => const [
      ('Mile 4', 2500, 4.0230, 9.2078),
      ('Down Beach', 3000, 4.0148, 9.2095),
      ('Newtown', 2800, 4.0180, 9.1990),
      ('Bota', 2200, 4.0290, 9.1830),
    ],
    'Douala' => const [
      ('Akwa', 1500, 4.0500, 9.7000),
      ('Bonapriso', 1800, 4.0300, 9.6900),
      ('Bonamoussadi', 2000, 4.0900, 9.7400),
      ('Makepe', 1800, 4.0700, 9.7600),
    ],
    'Yaoundé' => const [
      ('Bastos', 1500, 3.8900, 11.5100),
      ('Biyem-Assi', 1800, 3.8300, 11.4900),
      ('Mvan', 2000, 3.8200, 11.5300),
      ('Odza', 2500, 3.8000, 11.5200),
    ],
    _ => const [
      ('Molyko', 800, 4.1480, 9.2930),
      ('Great Soppo', 1200, 4.1660, 9.2750),
      ('Mile 17', 1500, 4.1330, 9.2900),
      ('Bokwango', 1000, 4.1465, 9.2570),
    ],
  };
  return [
    for (final (name, fee, lat, lng) in neighborhoods)
      DeliveryZone(
        id: '${depot.id}-zone-${name.toLowerCase().replaceAll(' ', '-')}',
        name: '$name, ${depot.city}',
        feeFcfa: fee,
        latitude: lat,
        longitude: lng,
        city: depot.city,
        distributorId: depot.id,
      ),
  ];
}
