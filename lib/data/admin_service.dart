import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/admin_config.dart';
import '../models/admin_user.dart';
import '../models/cash_reconciliation.dart';
import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import '../models/shop_item.dart';
import 'business_day.dart';
import 'order_mapper.dart';

/// Why an admin sign-in was refused.
enum AdminAuthError {
  /// Supabase rejected the email/password pair.
  invalidCredentials,

  /// The password was right but the email is not an active admin.
  unauthorized,

  /// The account exists but its email address is not confirmed yet.
  emailNotConfirmed,

  /// The request never reached Supabase.
  offline,
}

class AdminAuthException implements Exception {
  const AdminAuthException(this.error);

  final AdminAuthError error;

  @override
  String toString() => 'AdminAuthException($error)';
}

/// A refused admin write, mapped to something the UI can explain.
class AdminActionException implements Exception {
  const AdminActionException(this.code);

  /// `duplicate_email`, `super_admin_only`, `protected`, `invalid`,
  /// `forbidden`, `unavailable`.
  final String code;

  @override
  String toString() => 'AdminActionException($code)';
}

/// Each handover with the corrections signed onto it, so a receipt is read as
/// filed plus its deltas in one query.
const String _handoverSelect =
    '*,adjustments:cash_handover_adjustments(delta_fcfa,reason,created_at,adjusted_by_name)';

/// Admin Panel boundary.
///
/// Every read and write here runs as the signed-in Supabase user, so the
/// database's RLS policies remain the authority: the app never sees an
/// admin-only row unless `is_active_admin()` says it may.
abstract class AdminGateway {
  /// The persisted session's admin role, or null. Signs out a session whose
  /// account is no longer an active admin.
  Future<AdminIdentity?> restore();

  /// Throws [AdminAuthException]; never returns an identity for a non-admin.
  Future<AdminIdentity> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<List<Order>> fetchOrders({DateTime? since});
  Future<Order> confirmOrder(Order order);

  /// Assigns [rider]. [isTracked] defaults to the rider's own mode: a
  /// phone-call-only rider turns live GPS off for this delivery.
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked});
  Future<Order> advanceOrder(Order order);
  Future<Order> cancelOrder(Order order);

  /// Every rider's cash position for [day], grouped by depot: delivered cash
  /// orders against the handover each rider confirmed.
  Future<CashReconciliation> cashDay({DateTime? day});

  /// Earlier business days, across every depot, whose delivered cash has no
  /// confirmed handover.
  Future<List<OpenCashDay>> openCashDays({int days = 14});

  /// Signs a correction onto a confirmed handover: the receipt keeps the amount
  /// the rider filed and the difference is recorded with [reason], so a mistyped
  /// figure can be fixed without rewriting the day. The depot that owns the
  /// receipt may do the same from its portal.
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  });

  Future<List<GasProduct>> fetchProducts();
  Future<void> updateProductPrice(String id, int priceFcfa);
  Future<void> setProductAvailable(String id, bool isAvailable);

  Future<List<ShopItem>> fetchShopItems();
  Future<void> updateShopItemPrice(String id, int priceFcfa);
  Future<void> updateShopStock(String id, int stockQty);
  Future<void> setShopItemAvailable(String id, bool isAvailable);

  /// Uploads a product photo to the public `shop-images` bucket and returns
  /// its public URL. Storage RLS refuses anyone who is not an active admin.
  Future<String> uploadShopImage({
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  });

  /// Points an existing item at [imageUrl] at once, so a fresh photo is kept
  /// even if the rest of the form is abandoned.
  Future<ShopItem> updateShopItemImage(String id, String imageUrl);

  /// Creates a new shop item when [id] is null, otherwise saves every editable
  /// field (bilingual name, category, price, stock and availability).
  Future<ShopItem> saveShopItem({
    String? id,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    int? sortOrder,
  });

  Future<List<DeliveryZone>> fetchZones();
  Future<void> updateZoneFee(String id, int feeFcfa);

  Future<List<Rider>> fetchRiders();
  Future<void> setRiderOnline(String id, bool isOnline);
  Future<Rider> moveRider(
    Rider rider, {
    required double latitude,
    required double longitude,
  });

  /// Adds a rider when [id] is null, otherwise edits the existing one.
  ///
  /// A rider added here without an account is a phone-call-only rider created
  /// approved, because the admin is vouching for them in person.
  Future<Rider> saveRider({
    String? id,
    required String name,
    required String phone,
    required String plate,
    String city = 'Buea',
    String vehicleType = 'motorbike',
    String? idNumber,
    bool isOnline = false,
    bool usesApp = true,
    RiderApproval? approvalStatus,
    double latitude = 4.152,
    double longitude = 9.296,
  });

  /// Approve, reject or suspend an application. Only an active admin may do
  /// it; the database policy refuses everyone else.
  Future<Rider> setRiderApproval(String id, RiderApproval approval);

  // Super admin only. Delegated admins are refused by RLS in production and by
  // the mock in tests, so the UI lock is never the only protection.
  Future<List<AdminUser>> fetchAdmins();
  Future<AdminUser> grantAdmin(String email);
  Future<void> setAdminActive(String id, bool isActive);
  Future<void> removeAdmin(String id);
}

class SupabaseAdminGateway implements AdminGateway {
  SupabaseAdminGateway({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<AdminIdentity?> restore() async {
    if (_client.auth.currentUser == null) return null;
    try {
      // Read-only on purpose: every customer account also holds a Supabase
      // session, so a null answer here must not sign them out. A revoked
      // admin still loses every panel row to RLS.
      return await _identityFor();
    } catch (error) {
      debugPrint('GazDirect: admin session check failed ($error)');
      return null;
    }
  }

  @override
  Future<AdminIdentity> signIn({
    required String email,
    required String password,
  }) async {
    final address = email.trim().toLowerCase();
    try {
      await _client.auth.signInWithPassword(
        email: address,
        password: password,
      );
      final identity = await _identityFor();
      if (identity == null) {
        // Correct password, no admin row: do not leave a session behind.
        await _client.auth.signOut();
        throw const AdminAuthException(AdminAuthError.unauthorized);
      }
      return identity;
    } on AdminAuthException {
      rethrow;
    } on AuthException catch (error) {
      debugPrint('GazDirect: admin auth failed (${error.code})');
      throw AdminAuthException(_authError(error));
    } catch (error) {
      debugPrint('GazDirect: admin sign-in failed ($error)');
      throw const AdminAuthException(AdminAuthError.offline);
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<AdminIdentity?> _identityFor() async {
    final result = await _client.rpc('admin_session');
    if (result is! List || result.isEmpty) return null;
    final row = result.first;
    if (row is! Map) return null;
    final json = Map<String, dynamic>.from(row);
    if ((json['is_admin'] as bool?) != true) return null;
    return AdminIdentity.fromJson(json);
  }

  static AdminAuthError _authError(AuthException error) {
    final code = error.code ?? '';
    if (code == 'email_not_confirmed') return AdminAuthError.emailNotConfirmed;
    if (error.statusCode == '0' || code.isEmpty) return AdminAuthError.offline;
    return AdminAuthError.invalidCredentials;
  }

  @override
  Future<List<Order>> fetchOrders({DateTime? since}) async {
    try {
      final query = _client.from('orders').select(dispatchOrderSelect);
      final filtered = since == null
          ? query
          : query.gte('created_at', since.toUtc().toIso8601String());
      final rows = await filtered
          .order('created_at', ascending: false)
          .limit(200);
      return [for (final row in rows) orderFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<CashReconciliation> cashDay({DateTime? day}) async {
    try {
      // "Today" is the server's Douala day; a day the user picked is already a
      // calendar date, so it needs no conversion.
      final target = day == null
          ? await serverBusinessDay(_client)
          : cashDayOf(day);
      final orders = await _deliveredOn(target);
      final roster = await fetchRiders();
      final handoverRows = await _client
          .from('cash_handovers')
          .select(_handoverSelect)
          .eq('business_date', cashDateKey(target));
      final depotRows =
          await _client.from('distributors').select('id, business_name');
      return CashReconciliation.forDay(
        day: target,
        riders: roster,
        orders: orders,
        handovers: [
          for (final row in handoverRows)
            CashHandover.fromJson(Map<String, dynamic>.from(row)),
        ],
        depotNames: {
          for (final row in depotRows)
            if (row['id'] != null)
              '${row['id']}': (row['business_name'] as String?) ?? '',
        },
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
      throw const AdminActionException('invalid');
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
      throw AdminActionException(switch (error.code) {
        '42501' => 'forbidden',
        '22023' || 'P0002' => 'invalid',
        _ => 'unavailable',
      });
    } catch (error) {
      debugPrint('GazDirect: cash correction failed ($error)');
      throw const AdminActionException('unavailable');
    }
  }

  @override
  Future<List<OpenCashDay>> openCashDays({int days = 14}) async {
    try {
      final result = await _client.rpc(
        'open_cash_days',
        params: {'p_distributor_id': null, 'p_days': days},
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

  /// Every depot's orders delivered on [day]'s calendar day in Douala. Cash due
  /// is read by delivery time, so a late-night order closed after midnight is
  /// counted with the day its cash was collected, not the day it was placed.
  ///
  /// The window is the Douala day, not the phone's midnight: the two differ by
  /// an hour, which is the hour the depot used to lose.
  ///
  /// The delivered-cash filters are part of the query, not a pass over the
  /// result: the report used to pull every order delivered platform-wide that
  /// day and drop the mobile-money ones in Dart, which is the whole day's
  /// trading for two columns of it.
  Future<List<Order>> _deliveredOn(DateTime day) async {
    final window = businessDayWindow(day);
    final rows = await _client
        .from('orders')
        .select(dispatchOrderSelect)
        .eq('order_status', OrderStatus.delivered.id)
        .inFilter('payment_method', kCashPaymentMethodIds)
        .gte('delivered_at', window.start.toIso8601String())
        .lt('delivered_at', window.end.toIso8601String())
        .order('delivered_at', ascending: true);
    return [for (final row in rows) orderFromRow(row)];
  }

  @override
  Future<Order> confirmOrder(Order order) =>
      _updateOrder(order, {'order_status': 'confirmed'});

  @override
  Future<Order> advanceOrder(Order order) {
    final next = order.status.next;
    if (next == null) {
      throw StateError('Order ${order.code} is already closed');
    }
    return _updateOrder(order, {'order_status': next.id});
  }

  @override
  Future<Order> cancelOrder(Order order) =>
      _updateOrder(order, {'order_status': 'cancelled'});

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) =>
      _updateOrder(order, {
        'rider_id': rider.id,
        'is_tracked': ?isTracked,
      });

  Future<Order> _updateOrder(Order order, Map<String, dynamic> patch) async {
    try {
      final row = await _client
          .from('orders')
          .update(patch)
          .eq('id', order.id)
          .select(dispatchOrderSelect)
          .single();
      return orderFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<List<GasProduct>> fetchProducts() async {
    try {
      final rows = await _client
          .from('gas_products')
          .select()
          .order('sort_order', ascending: true);
      return [for (final row in rows) gasProductFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> updateProductPrice(String id, int priceFcfa) =>
      _write('gas_products', id, {'refill_price_fcfa': priceFcfa});

  @override
  Future<void> setProductAvailable(String id, bool isAvailable) =>
      _write('gas_products', id, {'is_available': isAvailable});

  @override
  Future<List<ShopItem>> fetchShopItems() async {
    try {
      final rows = await _client
          .from('shop_items')
          .select()
          .order('sort_order', ascending: true);
      return [for (final row in rows) ShopItem.fromJson(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> updateShopItemPrice(String id, int priceFcfa) =>
      _write('shop_items', id, {'price_fcfa': priceFcfa});

  @override
  Future<void> updateShopStock(String id, int stockQty) =>
      _write('shop_items', id, {'stock_qty': stockQty});

  @override
  Future<void> setShopItemAvailable(String id, bool isAvailable) =>
      _write('shop_items', id, {'is_available': isAvailable});

  @override
  Future<String> uploadShopImage({
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async {
    final storage = _client.storage.from(kShopImagesBucket);
    final path = '${DateTime.now().millisecondsSinceEpoch}-'
        '${_safeFileName(fileName)}';
    try {
      await storage.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          contentType: contentType ?? _contentTypeFor(fileName),
          cacheControl: '3600',
          upsert: false,
        ),
      );
      return storage.getPublicUrl(path);
    } catch (error) {
      debugPrint('GazDirect: shop image upload failed ($error)');
      throw const AdminActionException('upload_failed');
    }
  }

  @override
  Future<ShopItem> updateShopItemImage(String id, String imageUrl) async {
    try {
      final row = await _client
          .from('shop_items')
          .update({'image_url': imageUrl.trim()})
          .eq('id', id)
          .select()
          .single();
      return ShopItem.fromJson(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<ShopItem> saveShopItem({
    String? id,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    int? sortOrder,
  }) async {
    final image = imageUrl?.trim() ?? '';
    final payload = <String, dynamic>{
      'name_en': nameEn.trim(),
      'name_fr': nameFr.trim(),
      'category': category,
      'price_fcfa': priceFcfa,
      'stock_qty': stockQty,
      'is_available': isAvailable,
      'image_url': image.isEmpty ? null : image,
      'sort_order': ?sortOrder,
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
    } catch (error) {
      _fail(error);
    }
  }

  /// Browsers pick names like `My Photo (1).JPG`; Storage only takes simple
  /// paths, so keep the extension and flatten everything else.
  static String _safeFileName(String fileName) {
    final cleaned = fileName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9.]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (cleaned.isEmpty) return 'shop-item.jpg';
    if (RegExp(r'\.(jpe?g|png|webp)$').hasMatch(cleaned)) return cleaned;
    return '$cleaned.jpg';
  }

  static String _contentTypeFor(String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  @override
  Future<List<DeliveryZone>> fetchZones() async {
    try {
      final rows = await _client
          .from('delivery_zones')
          .select()
          .order('city', ascending: true)
          .order('neighborhood', ascending: true);
      return [for (final row in rows) deliveryZoneFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> updateZoneFee(String id, int feeFcfa) =>
      _write('delivery_zones', id, {'delivery_fee_fcfa': feeFcfa});

  @override
  Future<List<Rider>> fetchRiders() async {
    try {
      final rows = await _client
          .from('riders')
          .select()
          .order('full_name', ascending: true);
      return [for (final row in rows) riderFromRow(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> setRiderOnline(String id, bool isOnline) =>
      _write('riders', id, {'is_online': isOnline});

  @override
  Future<Rider> moveRider(
    Rider rider, {
    required double latitude,
    required double longitude,
  }) async {
    try {
      final row = await _client
          .from('riders')
          .update({
            'current_lat': latitude,
            'current_lng': longitude,
            'is_online': true,
          })
          .eq('id', rider.id)
          .select()
          .single();
      return riderFromRow(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<Rider> saveRider({
    String? id,
    required String name,
    required String phone,
    required String plate,
    String city = 'Buea',
    String vehicleType = 'motorbike',
    String? idNumber,
    bool isOnline = false,
    bool usesApp = true,
    RiderApproval? approvalStatus,
    double latitude = 4.152,
    double longitude = 9.296,
  }) async {
    final payload = <String, dynamic>{
      'full_name': name.trim(),
      'phone': phone.trim(),
      'bike_plate': plate.trim().toUpperCase(),
      'plate_number': plate.trim().toUpperCase(),
      'city': city,
      'vehicle_type': vehicleType,
      'id_number': ?idNumber?.trim(),
      'is_online': isOnline,
      'uses_app': usesApp,
      // A new rider added from the panel is vouched for by the admin; the
      // only rows that start pending are the ones riders apply for.
      'approval_status': approvalStatus?.id ?? (id == null ? 'approved' : null),
      'current_lat': latitude,
      'current_lng': longitude,
    };
    try {
      return await _saveRiderRow(id, payload);
    } on PostgrestException catch (error) {
      // A project that has not run the rider-registration migration yet has no
      // approval, plate or vehicle columns. Keep the original roster editor
      // working in that window.
      if (error.code != '42703') _fail(error);
      final legacy = Map<String, dynamic>.from(payload)
        ..remove('plate_number')
        ..remove('vehicle_type')
        ..remove('id_number')
        ..remove('approval_status');
      try {
        return await _saveRiderRow(id, legacy);
      } catch (error) {
        _fail(error);
      }
    } catch (error) {
      _fail(error);
    }
  }

  Future<Rider> _saveRiderRow(
    String? id,
    Map<String, dynamic> payload,
  ) async {
    final row = id == null
        ? await _client.from('riders').insert(payload).select().single()
        : await _client
            .from('riders')
            .update(payload)
            .eq('id', id)
            .select()
            .single();
    return riderFromRow(row);
  }

  @override
  Future<Rider> setRiderApproval(String id, RiderApproval approval) async {
    final payload = <String, dynamic>{'approval_status': approval.id};
    // A rider who is no longer approved must not stay on shift.
    if (!approval.isApproved) payload['is_online'] = false;
    try {
      final row = await _client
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
  Future<List<AdminUser>> fetchAdmins() async {
    try {
      final rows = await _client
          .from('admin_users')
          .select()
          .order('created_at', ascending: true);
      return [for (final row in rows) AdminUser.fromJson(row)];
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<AdminUser> grantAdmin(String email) async {
    try {
      final row = await _client
          .from('admin_users')
          .insert({'email': email.trim().toLowerCase(), 'role': 'admin'})
          .select()
          .single();
      return AdminUser.fromJson(row);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> setAdminActive(String id, bool isActive) async {
    try {
      await _client
          .from('admin_users')
          .update({'is_active': isActive})
          .eq('id', id);
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Future<void> removeAdmin(String id) async {
    try {
      await _client.from('admin_users').delete().eq('id', id);
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> _write(
    String table,
    String id,
    Map<String, dynamic> patch,
  ) async {
    try {
      await _client.from(table).update(patch).eq('id', id);
    } catch (error) {
      _fail(error);
    }
  }

  /// Turns PostgREST failures into codes the panel can explain, without
  /// pretending a refused write succeeded.
  static Never _fail(Object error) {
    if (error is AdminActionException || error is AdminAuthException) {
      throw error;
    }
    if (error is PostgrestException) {
      switch (error.code) {
        case '23505':
          throw const AdminActionException('duplicate_email');
        case '42501':
          throw const AdminActionException('super_admin_only');
        case '22000':
        case 'P0001':
          throw const AdminActionException('protected');
      }
    }
    debugPrint('GazDirect: admin call failed ($error)');
    throw const AdminActionException('unavailable');
  }
}

/// Release fallback when Supabase could not be reached at startup.
class UnavailableAdminGateway implements AdminGateway {
  const UnavailableAdminGateway();

  Never _offline() => throw const AdminAuthException(AdminAuthError.offline);

  Never _unavailable() => throw const AdminActionException('unavailable');

  @override
  Future<AdminIdentity?> restore() async => null;

  @override
  Future<AdminIdentity> signIn({
    required String email,
    required String password,
  }) async =>
      _offline();

  @override
  Future<void> signOut() async {}

  @override
  Future<List<Order>> fetchOrders({DateTime? since}) async => _unavailable();

  @override
  Future<Order> confirmOrder(Order order) async => _unavailable();

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async =>
      _unavailable();

  @override
  Future<Order> advanceOrder(Order order) async => _unavailable();

  @override
  Future<Order> cancelOrder(Order order) async => _unavailable();

  @override
  Future<CashReconciliation> cashDay({DateTime? day}) async => _unavailable();

  @override
  Future<List<OpenCashDay>> openCashDays({int days = 14}) async =>
      _unavailable();

  @override
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  }) async => _unavailable();

  @override
  Future<List<GasProduct>> fetchProducts() async => _unavailable();

  @override
  Future<void> updateProductPrice(String id, int priceFcfa) async =>
      _unavailable();

  @override
  Future<void> setProductAvailable(String id, bool isAvailable) async =>
      _unavailable();

  @override
  Future<List<ShopItem>> fetchShopItems() async => _unavailable();

  @override
  Future<void> updateShopItemPrice(String id, int priceFcfa) async =>
      _unavailable();

  @override
  Future<void> updateShopStock(String id, int stockQty) async => _unavailable();

  @override
  Future<void> setShopItemAvailable(String id, bool isAvailable) async =>
      _unavailable();

  @override
  Future<String> uploadShopImage({
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async =>
      _unavailable();

  @override
  Future<ShopItem> updateShopItemImage(String id, String imageUrl) async =>
      _unavailable();

  @override
  Future<ShopItem> saveShopItem({
    String? id,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    int? sortOrder,
  }) async =>
      _unavailable();

  @override
  Future<List<DeliveryZone>> fetchZones() async => _unavailable();

  @override
  Future<void> updateZoneFee(String id, int feeFcfa) async => _unavailable();

  @override
  Future<List<Rider>> fetchRiders() async => _unavailable();

  @override
  Future<void> setRiderOnline(String id, bool isOnline) async => _unavailable();

  @override
  Future<Rider> moveRider(
    Rider rider, {
    required double latitude,
    required double longitude,
  }) async =>
      _unavailable();

  @override
  Future<Rider> saveRider({
    String? id,
    required String name,
    required String phone,
    required String plate,
    String city = 'Buea',
    String vehicleType = 'motorbike',
    String? idNumber,
    bool isOnline = false,
    bool usesApp = true,
    RiderApproval? approvalStatus,
    double latitude = 4.152,
    double longitude = 9.296,
  }) async =>
      _unavailable();

  @override
  Future<Rider> setRiderApproval(String id, RiderApproval approval) async =>
      _unavailable();

  @override
  Future<List<AdminUser>> fetchAdmins() async => _unavailable();

  @override
  Future<AdminUser> grantAdmin(String email) async => _unavailable();

  @override
  Future<void> setAdminActive(String id, bool isActive) async => _unavailable();

  @override
  Future<void> removeAdmin(String id) async => _unavailable();
}

/// In-memory admin backend for tests and offline demos.
///
/// It mirrors the database rules that matter to the UI: only active admins may
/// read or write, only the super admin may touch the team, and the owner row is
/// protected from removal or deactivation.
class MockAdminGateway implements AdminGateway {
  MockAdminGateway({
    String ownerEmail = kSuperAdminEmail,
    this.password = 'admin1234',
    List<Order>? orders,
    List<Rider>? riders,
    List<CashHandover>? handovers,
  })  : _admins = [
          AdminUser(
            id: 'admin-owner',
            email: ownerEmail.toLowerCase(),
            role: 'super_admin',
            addedBy: 'bootstrap',
            createdAt: DateTime(2026, 11, 27),
          ),
        ],
        _orders = List.of(orders ?? _seedOrders()),
        _products = List.of(demoProducts),
        _shopItems = List.of(demoShopItems),
        _zones = List.of(demoZones),
        _riders = List.of(riders ?? [demoRider]),
        _handovers = List.of(handovers ?? const <CashHandover>[]);

  final String password;
  final List<AdminUser> _admins;
  final List<Order> _orders;
  final List<GasProduct> _products;
  final List<ShopItem> _shopItems;
  final List<DeliveryZone> _zones;
  final List<Rider> _riders;
  final List<CashHandover> _handovers;
  AdminIdentity? _signedIn;
  int _riderSeq = 1;
  int _shopSeq = 1;
  int _uploadSeq = 1;

  static List<Order> _seedOrders() => [
        Order(
          id: 'GD-9101',
          productId: 'tradex-12-5',
          brand: 'Tradex',
          sizeKg: 12.5,
          quantity: 1,
          unitPriceFcfa: 7900,
          deliveryFeeFcfa: 800,
          zoneName: 'Molyko Zone',
          landmark: "Bong's Hostel, 2nd floor, black gate",
          latitude: 4.148,
          longitude: 9.293,
          paymentMethod: PaymentMethod.cashOnDelivery,
          status: OrderStatus.confirmed,
          rawStatus: 'confirming',
          customerPhone: '677123456',
          city: 'Buea',
          createdAt: DateTime.now(),
        ),
        Order(
          id: 'GD-9102',
          productId: 'bocom-12-5',
          brand: 'Bocom',
          sizeKg: 12.5,
          quantity: 1,
          unitPriceFcfa: 6500,
          deliveryFeeFcfa: 2500,
          zoneName: 'Mile 4 Zone',
          landmark: 'Opposite the market, blue gate',
          latitude: 4.023,
          longitude: 9.2078,
          paymentMethod: PaymentMethod.cashOnDelivery,
          status: OrderStatus.enRoute,
          rawStatus: 'en_route',
          customerPhone: '699887766',
          city: 'Limbe',
          createdAt: DateTime.now(),
          riderId: demoRider.id,
          rider: demoRider,
        ),
      ];

  @override
  Future<AdminIdentity?> restore() async => _signedIn;

  @override
  Future<AdminIdentity> signIn({
    required String email,
    required String password,
  }) async {
    if (password != this.password) {
      throw const AdminAuthException(AdminAuthError.invalidCredentials);
    }
    final row = _findAdmin(email);
    if (row == null || !row.isActive) {
      throw const AdminAuthException(AdminAuthError.unauthorized);
    }
    _signedIn = AdminIdentity(email: row.email, role: row.role);
    return _signedIn!;
  }

  @override
  Future<void> signOut() async {
    _signedIn = null;
  }

  AdminUser? _findAdmin(String email) {
    final address = email.trim().toLowerCase();
    for (final admin in _admins) {
      if (admin.email == address) return admin;
    }
    return null;
  }

  void _requireAdmin() {
    if (_signedIn == null) {
      throw const AdminActionException('not_signed_in');
    }
  }

  void _requireSuper() {
    if (_signedIn?.isSuperAdmin != true) {
      throw const AdminActionException('super_admin_only');
    }
  }

  @override
  Future<List<Order>> fetchOrders({DateTime? since}) async {
    _requireAdmin();
    final rows = since == null
        ? _orders
        : _orders.where((order) => !order.createdAt.isBefore(since)).toList();
    return List.of(rows)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<Order> confirmOrder(Order order) async {
    _requireAdmin();
    return _replace(
      order.copyWith(status: OrderStatus.confirmed, rawStatus: 'confirmed'),
    );
  }

  @override
  Future<Order> assignRider(Order order, Rider rider, {bool? isTracked}) async {
    _requireAdmin();
    return _replace(order.copyWith(
      rider: rider,
      riderId: rider.id,
      isTracked: isTracked ?? rider.usesApp,
    ));
  }

  @override
  Future<Order> advanceOrder(Order order) async {
    _requireAdmin();
    final next = order.status.next;
    if (next == null) {
      throw StateError('Order ${order.code} is already closed');
    }
    // Matches the `orders_settle_cash` trigger on the server.
    final settlesCash = next == OrderStatus.delivered &&
        order.paymentMethod == PaymentMethod.cashOnDelivery;
    return _replace(order.copyWith(
      status: next,
      rawStatus: next.id,
      deliveredAt: next == OrderStatus.delivered ? DateTime.now() : null,
      paymentStatus: settlesCash ? PaymentStatus.paid : null,
    ));
  }

  @override
  Future<Order> cancelOrder(Order order) async {
    _requireAdmin();
    return _replace(
      order.copyWith(status: OrderStatus.cancelled, rawStatus: 'cancelled'),
    );
  }

  @override
  Future<CashReconciliation> cashDay({DateTime? day}) async {
    _requireAdmin();
    return CashReconciliation.forDay(
      day: day == null ? businessDayOf(DateTime.now()) : cashDayOf(day),
      riders: _riders,
      orders: _orders,
      handovers: _handovers,
    );
  }

  @override
  Future<List<OpenCashDay>> openCashDays({int days = 14}) async {
    _requireAdmin();
    return CashReconciliation.openDays(
      today: businessDayOf(DateTime.now()),
      riders: _riders,
      orders: _orders,
      handovers: _handovers,
      days: days,
    );
  }

  @override
  Future<void> adjustCashHandover({
    required String handoverId,
    required int amountFcfa,
    required String reason,
  }) async {
    _requireAdmin();
    final index = _handovers.indexWhere((row) => row.id == handoverId);
    final corrected = index < 0
        ? null
        : _handovers[index].corrected(
            amountFcfa,
            reason,
            by: _signedIn?.email,
          );
    if (corrected == null) {
      throw const AdminActionException('invalid');
    }
    _handovers[index] = corrected;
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
  Future<List<GasProduct>> fetchProducts() async {
    _requireAdmin();
    return List.of(_products);
  }

  @override
  Future<void> updateProductPrice(String id, int priceFcfa) async {
    _requireAdmin();
    _replaceProduct(id, (product) => product.copyWith(priceFcfa: priceFcfa));
  }

  @override
  Future<void> setProductAvailable(String id, bool isAvailable) async {
    _requireAdmin();
    _replaceProduct(id, (product) => product.copyWith(isAvailable: isAvailable));
  }

  void _replaceProduct(String id, GasProduct Function(GasProduct) change) {
    final index = _products.indexWhere((product) => product.id == id);
    if (index >= 0) _products[index] = change(_products[index]);
  }

  @override
  Future<List<ShopItem>> fetchShopItems() async {
    _requireAdmin();
    return List.of(_shopItems);
  }

  @override
  Future<void> updateShopItemPrice(String id, int priceFcfa) async {
    _requireAdmin();
    _replaceShopItem(id, (item) => item.copyWith(priceFcfa: priceFcfa));
  }

  @override
  Future<void> updateShopStock(String id, int stockQty) async {
    _requireAdmin();
    _replaceShopItem(id, (item) => item.copyWith(stockQty: stockQty));
  }

  @override
  Future<void> setShopItemAvailable(String id, bool isAvailable) async {
    _requireAdmin();
    _replaceShopItem(id, (item) => item.copyWith(isAvailable: isAvailable));
  }

  void _replaceShopItem(String id, ShopItem Function(ShopItem) change) {
    final index = _shopItems.indexWhere((item) => item.id == id);
    if (index >= 0) _shopItems[index] = change(_shopItems[index]);
  }

  @override
  Future<String> uploadShopImage({
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async {
    _requireAdmin();
    if (bytes.isEmpty) {
      throw const AdminActionException('upload_failed');
    }
    final safe = fileName.trim().isEmpty
        ? 'shop-item.jpg'
        : fileName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9.]+'), '-');
    return 'https://mock.supabase.co/storage/v1/object/public/'
        '$kShopImagesBucket/${_uploadSeq++}-$safe';
  }

  @override
  Future<ShopItem> updateShopItemImage(String id, String imageUrl) async {
    _requireAdmin();
    final index = _shopItems.indexWhere((item) => item.id == id);
    if (index < 0) throw const AdminActionException('unavailable');
    final updated = _shopItems[index].copyWith(imageUrl: imageUrl.trim());
    _shopItems[index] = updated;
    return updated;
  }

  @override
  Future<ShopItem> saveShopItem({
    String? id,
    required String nameEn,
    required String nameFr,
    required String category,
    required int priceFcfa,
    required int stockQty,
    required bool isAvailable,
    String? imageUrl,
    int? sortOrder,
  }) async {
    _requireAdmin();
    if (priceFcfa <= 0 || stockQty < 0) {
      throw const AdminActionException('protected');
    }
    final image = imageUrl?.trim() ?? '';
    final index = id == null
        ? -1
        : _shopItems.indexWhere((item) => item.id == id);
    if (id != null && index < 0) {
      throw const AdminActionException('unavailable');
    }
    final existing = index >= 0 ? _shopItems[index] : null;
    final item = ShopItem(
      id: id ?? 'shop-new-${_shopSeq++}',
      nameEn: nameEn.trim(),
      nameFr: nameFr.trim(),
      category: category,
      priceFcfa: priceFcfa,
      stockQty: stockQty,
      isAvailable: isAvailable,
      sortOrder: sortOrder ?? existing?.sortOrder ?? 0,
      imageUrl: image.isEmpty ? existing?.imageUrl : image,
    );
    if (index >= 0) {
      _shopItems[index] = item;
    } else {
      _shopItems.add(item);
    }
    return item;
  }

  @override
  Future<List<DeliveryZone>> fetchZones() async {
    _requireAdmin();
    return List.of(_zones);
  }

  @override
  Future<void> updateZoneFee(String id, int feeFcfa) async {
    _requireAdmin();
    final index = _zones.indexWhere((zone) => zone.id == id);
    if (index >= 0) _zones[index] = _zones[index].copyWith(feeFcfa: feeFcfa);
  }

  @override
  Future<List<Rider>> fetchRiders() async {
    _requireAdmin();
    return List.of(_riders);
  }

  @override
  Future<void> setRiderOnline(String id, bool isOnline) async {
    _requireAdmin();
    final index = _riders.indexWhere((rider) => rider.id == id);
    if (index >= 0) {
      _riders[index] = _riders[index].copyWith(isOnline: isOnline);
    }
  }

  @override
  Future<Rider> moveRider(
    Rider rider, {
    required double latitude,
    required double longitude,
  }) async {
    _requireAdmin();
    final updated = rider.copyWith(
      latitude: latitude,
      longitude: longitude,
      isOnline: true,
    );
    final index = _riders.indexWhere((row) => row.id == rider.id);
    if (index >= 0) _riders[index] = updated;
    return updated;
  }

  @override
  Future<Rider> saveRider({
    String? id,
    required String name,
    required String phone,
    required String plate,
    String city = 'Buea',
    String vehicleType = 'motorbike',
    String? idNumber,
    bool isOnline = false,
    bool usesApp = true,
    RiderApproval? approvalStatus,
    double latitude = 4.152,
    double longitude = 9.296,
  }) async {
    _requireAdmin();
    Rider? existing;
    if (id != null) {
      for (final row in _riders) {
        if (row.id == id) {
          existing = row;
          break;
        }
      }
      if (existing == null) {
        throw const AdminActionException('unavailable');
      }
    }
    final rider = Rider(
      id: id ?? 'rider-${_riderSeq++}',
      name: name.trim(),
      bikePlate: plate.trim().toUpperCase(),
      phone: phone.trim(),
      userId: existing?.userId,
      city: city,
      vehicleType: vehicleType,
      idNumber: idNumber?.trim(),
      usesApp: usesApp,
      approvalStatus: approvalStatus ??
          existing?.approvalStatus ??
          RiderApproval.approved,
      latitude: latitude,
      longitude: longitude,
      isOnline: isOnline,
    );
    final index = _riders.indexWhere((row) => row.id == rider.id);
    if (index >= 0) {
      _riders[index] = rider;
    } else {
      _riders.add(rider);
    }
    return rider;
  }

  @override
  Future<Rider> setRiderApproval(String id, RiderApproval approval) async {
    _requireAdmin();
    final index = _riders.indexWhere((row) => row.id == id);
    if (index < 0) throw const AdminActionException('unavailable');
    final updated = _riders[index].copyWith(
      approvalStatus: approval,
      isOnline: approval.isApproved ? null : false,
    );
    _riders[index] = updated;
    return updated;
  }

  @override
  Future<List<AdminUser>> fetchAdmins() async {
    _requireSuper();
    return List.of(_admins);
  }

  @override
  Future<AdminUser> grantAdmin(String email) async {
    _requireSuper();
    final address = email.trim().toLowerCase();
    if (_findAdmin(address) != null) {
      throw const AdminActionException('duplicate_email');
    }
    final admin = AdminUser(
      id: 'admin-${_admins.length + 1}',
      email: address,
      role: 'admin',
      addedBy: _signedIn?.email,
      createdAt: DateTime.now(),
    );
    _admins.add(admin);
    return admin;
  }

  @override
  Future<void> setAdminActive(String id, bool isActive) async {
    _requireSuper();
    final index = _admins.indexWhere((admin) => admin.id == id);
    if (index < 0) return;
    final target = _admins[index];
    if (target.email == kSuperAdminEmail && !isActive) {
      throw const AdminActionException('protected');
    }
    _admins[index] = AdminUser(
      id: target.id,
      email: target.email,
      role: target.role,
      isActive: isActive,
      addedBy: target.addedBy,
      createdAt: target.createdAt,
    );
  }

  @override
  Future<void> removeAdmin(String id) async {
    _requireSuper();
    final index = _admins.indexWhere((admin) => admin.id == id);
    if (index < 0) return;
    if (_admins[index].email == kSuperAdminEmail) {
      throw const AdminActionException('protected');
    }
    _admins.removeAt(index);
  }
}
