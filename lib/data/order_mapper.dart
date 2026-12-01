import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/order_review.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import '../models/shop_item.dart';

/// Customer select: the riders table is private, so the rider is loaded
/// separately through `guest_order_rider` / `dispatchOrderSelect`.
const String orderSelect =
    '*, product:gas_products(brand, weight_kg, refill_price_fcfa), '
    'review:order_reviews(depot_rating, rider_rating, comment, created_at)';

/// Dispatch select, valid only with a `x-dispatch-token` session.
const String dispatchOrderSelect = '$orderSelect, rider:riders(*)';

Order orderFromRow(Map<String, dynamic> row) {
  final product = row['product'] as Map<String, dynamic>?;
  final rider = row['rider'] as Map<String, dynamic>?;
  final quantity = (row['quantity'] as num?)?.toInt() ?? 1;
  // Accessories-only rows have quantity 0 and no product refill price.
  final divisor = quantity > 0 ? quantity : 1;
  final unitPrice = (product?['refill_price_fcfa'] as num?)?.toInt() ??
      (((row['subtotal_fcfa'] as num?)?.toInt() ?? 0) ~/ divisor);
  final neighborhood = (row['neighborhood'] as String? ?? '').trim();

  return Order(
    id: row['id'] as String,
    productId: row['product_id'] as String? ?? '',
    brand: product?['brand'] as String? ?? 'Gas',
    sizeKg: (product?['weight_kg'] as num?)?.toDouble() ?? 12.5,
    quantity: quantity,
    unitPriceFcfa: unitPrice,
    deliveryFeeFcfa: (row['delivery_fee_fcfa'] as num?)?.toInt() ?? 0,
    zoneName: neighborhood.isEmpty ? 'Molyko Zone' : '$neighborhood Zone',
    landmark: row['landmark_note'] as String? ?? '',
    latitude: (row['delivery_lat'] as num?)?.toDouble() ?? 4.148,
    longitude: (row['delivery_lng'] as num?)?.toDouble() ?? 9.293,
    paymentMethod: PaymentMethod.fromId(row['payment_method'] as String?),
    status: OrderStatus.fromId(row['order_status'] as String?),
    paymentStatus: PaymentStatus.fromId(row['payment_status'] as String?),
    customerPhone: row['customer_phone'] as String? ?? '',
    city: row['city'] as String? ?? '',
    rawStatus: row['order_status'] as String? ?? '',
    isTracked: row['is_tracked'] as bool? ?? true,
    distributorId: row['distributor_id'] as String? ?? '',
    riderId: row['rider_id'] as String?,
    createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
        DateTime.now(),
    deliveredAt: DateTime.tryParse(row['delivered_at'] as String? ?? ''),
    rider: rider == null ? null : Rider.fromJson(rider),
    review: OrderReview.fromJson(row['review']),
    declineCode: row['decline_code'] as String? ?? '',
    declineNote: row['decline_note'] as String? ?? '',
    declinedAt: DateTime.tryParse(row['declined_at'] as String? ?? ''),
    accessories: accessoryLinesFromJson(row['accessory_items']),
  );
}

Rider riderFromRow(Map<String, dynamic> row) => Rider.fromJson(row);

/// Row returned by `rider_jobs()`: the order columns plus the cylinder and the
/// customer name the approved rider needs for the drop-off card.
Order orderFromRiderJob(Map<String, dynamic> row) {
  final brand = (row['brand'] as String? ?? '').trim();
  final quantity = (row['quantity'] as num?)?.toInt() ?? 1;
  final neighborhood = (row['neighborhood'] as String? ?? '').trim();

  return Order(
    id: row['id'] as String,
    productId: row['product_id'] as String? ?? '',
    brand: brand.isEmpty ? 'Gas' : brand,
    sizeKg: (row['weight_kg'] as num?)?.toDouble() ?? 12.5,
    quantity: quantity,
    unitPriceFcfa: (row['unit_price_fcfa'] as num?)?.toInt() ?? 0,
    deliveryFeeFcfa: (row['delivery_fee_fcfa'] as num?)?.toInt() ?? 0,
    zoneName: neighborhood.isEmpty ? 'Molyko Zone' : '$neighborhood Zone',
    landmark: row['landmark_note'] as String? ?? '',
    latitude: (row['delivery_lat'] as num?)?.toDouble() ?? 4.148,
    longitude: (row['delivery_lng'] as num?)?.toDouble() ?? 9.293,
    paymentMethod: PaymentMethod.fromId(row['payment_method'] as String?),
    status: OrderStatus.fromId(row['order_status'] as String?),
    paymentStatus: PaymentStatus.fromId(row['payment_status'] as String?),
    customerPhone: row['customer_phone'] as String? ?? '',
    customerName: row['customer_name'] as String? ?? '',
    city: row['city'] as String? ?? '',
    rawStatus: row['order_status'] as String? ?? '',
    isTracked: row['is_tracked'] as bool? ?? true,
    distributorId: row['distributor_id'] as String? ?? '',
    riderId: row['rider_id'] as String?,
    createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
        DateTime.now(),
    deliveredAt: DateTime.tryParse(row['delivered_at'] as String? ?? ''),
    accessories: accessoryLinesFromJson(row['accessory_items']),
  );
}

/// Safe rider row returned by `guest_order_rider`.
///
/// The RPC uses `rider_name`; renaming it to `full_name` lets [Rider.fromJson]
/// own the field defaults. `phone` is filled only for a phone-call-only
/// delivery, which is the one case where the customer must be able to call.
Rider riderFromOrderRpc(Map<String, dynamic> row, String riderId) =>
    Rider.fromJson({...row, 'id': riderId, 'full_name': row['rider_name']});

/// Rider block embedded in an `order_changed` broadcast.
Rider? riderFromBroadcast(Object? payload) {
  if (payload is! Map) return null;
  return Rider.fromJson(Map<String, dynamic>.from(payload));
}

GasProduct gasProductFromRow(Map<String, dynamic> row, {bool isTopPick = false}) {
  final accent = _hexColor(row['accent_hex']);
  return GasProduct(
    id: row['id'] as String,
    brand: row['brand'] as String,
    sizeKg: (row['weight_kg'] as num).toDouble(),
    priceFcfa: (row['refill_price_fcfa'] as num).toInt(),
    newCylinderPriceFcfa: (row['new_cylinder_price_fcfa'] as num?)?.toInt(),
    accentValue: accent,
    cylinderValue: accent,
    isLastOrdered: isTopPick,
    isAvailable: row['is_available'] as bool? ?? true,
    distributorId: row['distributor_id'] as String? ?? '',
  );
}

DeliveryZone deliveryZoneFromRow(Map<String, dynamic> row) {
  final neighborhood = (row['neighborhood'] as String? ?? '').trim();
  final city = (row['city'] as String? ?? '').trim();
  return DeliveryZone(
    id: row['id'] as String,
    name: neighborhood.isEmpty
        ? city
        : neighborhood == city
            ? city
            : '$neighborhood, $city',
    feeFcfa: (row['delivery_fee_fcfa'] as num).toInt(),
    latitude: (row['latitude'] as num?)?.toDouble() ?? 4.148,
    longitude: (row['longitude'] as num?)?.toDouble() ?? 9.293,
    city: city,
    distributorId: row['distributor_id'] as String? ?? '',
  );
}

int _hexColor(Object? value) {
  if (value is String) {
    final hex = value.replaceFirst('#', '').trim();
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed != null) {
      return hex.length <= 6 ? 0xFF000000 | parsed : parsed;
    }
  }
  return 0xFFFF5A1F;
}
