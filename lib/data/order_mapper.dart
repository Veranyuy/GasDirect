import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';
import '../models/rider.dart';
import '../models/shop_item.dart';

/// Joined select used by the customer list and the dispatch console.
const String orderSelect =
    '*, product:gas_products(brand, weight_kg, refill_price_fcfa), '
    'rider:riders(*)';

Order orderFromRow(Map<String, dynamic> row) {
  final product = row['product'] as Map<String, dynamic>?;
  final rider = row['rider'] as Map<String, dynamic>?;
  final quantity = (row['quantity'] as num?)?.toInt() ?? 1;
  final unitPrice = (product?['refill_price_fcfa'] as num?)?.toInt() ??
      (((row['subtotal_fcfa'] as num?)?.toInt() ?? 0) ~/ quantity);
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
    createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
        DateTime.now(),
    rider: rider == null ? null : Rider.fromJson(rider),
    accessories: accessoryLinesFromJson(row['accessory_items']),
  );
}

Rider riderFromRow(Map<String, dynamic> row) => Rider.fromJson(row);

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
    accentValue: accent,
    cylinderValue: accent,
    isLastOrdered: isTopPick,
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
