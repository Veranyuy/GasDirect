import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/shop_item.dart';
import 'gas_repository.dart';
import 'order_mapper.dart';

/// Live implementation backed by the GazDirect Supabase project
/// (tables: gas_products, delivery_zones, riders, orders).
class SupabaseGasRepository implements GasRepository {
  SupabaseGasRepository({required this.guestId, SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Sent as `x-guest-id`; the `orders` RLS policies only return/accept rows
  /// carrying this value.
  final String guestId;

  @override
  Future<List<GasProduct>> fetchProducts() async {
    final rows = await _client
        .from('gas_products')
        .select()
        .eq('is_available', true)
        .order('sort_order', ascending: true);
    return [
      for (var i = 0; i < rows.length; i++)
        gasProductFromRow(rows[i], isTopPick: i == 0),
    ];
  }

  @override
  Future<List<DeliveryZone>> fetchZones() async {
    final rows = await _client
        .from('delivery_zones')
        .select()
        .order('delivery_fee_fcfa', ascending: true);
    return [for (final row in rows) deliveryZoneFromRow(row)];
  }

  @override
  Future<List<ShopItem>> fetchShopItems() async {
    final rows = await _client
        .from('shop_items')
        .select()
        .eq('is_available', true)
        .order('sort_order', ascending: true);
    return [for (final row in rows) ShopItem.fromJson(row)];
  }

  @override
  Future<List<Order>> fetchOrders() async {
    final rows = await _client
        .from('orders')
        .select(orderSelect)
        .eq('guest_id', guestId)
        .order('created_at', ascending: false)
        .limit(50);
    final orders = [for (final row in rows) orderFromRow(row)];
    return [for (final order in orders) await _hydrateRider(order)];
  }

  /// The riders table is dispatch-only; guests read the assigned rider's safe
  /// fields through `guest_order_rider` (name, plate, rating, live GPS). Closed
  /// orders have no rider card on either side, so they are never hydrated.
  Future<Order> _hydrateRider(Order order) async {
    final riderId = order.riderId;
    if (riderId == null || !order.status.isActive) return order;
    try {
      final result = await _client.rpc(
        'guest_order_rider',
        params: {'p_order_id': order.id},
      );
      final row = result is List && result.isNotEmpty ? result.first : null;
      if (row is! Map) return order;
      return order.copyWith(
        rider: riderFromOrderRpc(
          Map<String, dynamic>.from(row),
          riderId,
        ),
      );
    } catch (error) {
      debugPrint('GazDirect: rider lookup failed ($error)');
      return order;
    }
  }

  @override
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async {
    final result = await _client.rpc(
      'lookup_guest_order',
      params: {'p_order_code': code, 'p_phone': phone},
    );
    if (result is! Map) return null;
    return _hydrateRider(orderFromRow(Map<String, dynamic>.from(result)));
  }

  @override
  Future<void> confirmDelivery(String orderId) async {
    await _client.rpc(
      'guest_confirm_delivery',
      params: {'p_order_id': orderId},
    );
  }

  @override
  Future<void> cancelOrder(String orderId) async {
    // Ownership and the pre-dispatch window are checked server-side; the RPC
    // returns an error code the UI turns into a message.
    await _client.rpc(
      'cancel_order',
      params: {'p_order_id': orderId},
    );
  }

  @override
  Future<void> submitReview({
    required String orderId,
    required int depotRating,
    int? riderRating,
    String? comment,
  }) async {
    final note = (comment ?? '').trim();
    try {
      await _client.rpc(
        'submit_order_review',
        params: {
          'p_order_id': orderId,
          'p_depot_rating': depotRating,
          'p_rider_rating': riderRating,
          'p_comment': note.isEmpty ? null : note,
        },
      );
    } on PostgrestException catch (error) {
      // `order_reviews.order_id` is unique; the RPC reports that as a normal
      // duplicate so the screen can say the delivery was already rated.
      if (error.code == '23505') {
        throw const ReviewException(alreadyReviewed: true);
      }
      rethrow;
    }
  }

  @override
  Future<Order> createOrder(Order draft) async {
    final neighborhood = draft.zoneName.replaceAll(' Zone', '').trim();
    // The chosen depot owns the city; the trigger re-derives both server-side,
    // so a tampered value cannot move an order between distributors.
    final city = draft.city.isNotEmpty
        ? draft.city
        : await _cityFor(
            neighborhood,
            distributorId: draft.distributorId,
          );
    final hasGas = draft.hasGas;
    final inserted = await _client
        .from('orders')
        .insert({
          // Accessories-only orders carry no gas product.
          'product_id': hasGas ? draft.productId : null,
          'guest_id': guestId,
          'quantity': hasGas ? draft.quantity : 0,
          'accessory_items': [
            for (final line in draft.accessories) line.toJson(),
          ],
          'customer_phone': draft.customerPhone,
          // Totals and the accessory snapshot are recalculated by the
          // orders_guard_insert trigger from the catalogue prices and the zone
          // fee, so a client cannot tamper with them.
          'order_type': hasGas ? 'refill' : 'accessories',
          'distributor_id':
              draft.distributorId.isEmpty ? null : draft.distributorId,
          'city': city,
          'neighborhood': neighborhood,
          'landmark_note': draft.landmark,
          'delivery_lat': draft.latitude,
          'delivery_lng': draft.longitude,
          'subtotal_fcfa': draft.subtotalFcfa,
          'delivery_fee_fcfa': draft.deliveryFeeFcfa,
          'total_fcfa': draft.totalFcfa,
          'payment_method': draft.paymentMethod.id,
          'payment_status': draft.paymentStatus.id,
          // Dispatch confirms the order; the rider is assigned from the console.
          'order_status': OrderStatus.confirmed.id,
        })
        .select(orderSelect)
        .single();
    return orderFromRow(inserted);
  }

  /// The zone row owns the city. The lookup stays inside the order's own depot,
  /// so a neighbourhood priced by two depots cannot pick the wrong town; the
  /// insert trigger re-derives the city from the depot anyway.
  Future<String> _cityFor(String neighborhood, {String? distributorId}) async {
    try {
      final query = _client
          .from('delivery_zones')
          .select('city')
          .eq('neighborhood', neighborhood);
      final scoped = distributorId == null || distributorId.isEmpty
          ? query
          : query.eq('distributor_id', distributorId);
      final rows = await scoped.limit(1);
      if (rows.isNotEmpty) {
        final city = rows.first['city'] as String?;
        if (city != null && city.isNotEmpty) return city;
      }
    } catch (error) {
      debugPrint('GazDirect: zone lookup failed ($error)');
    }
    return '';
  }
}
