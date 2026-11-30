import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/shop_item.dart';
import '../utils/payment_phone.dart';

/// Data boundary for the app. Swap [MockGasRepository] for a Supabase-backed
/// implementation (tables: gas_products, delivery_zones, riders, orders)
/// without touching the screens.
abstract class GasRepository {
  const GasRepository();

  Future<List<GasProduct>> fetchProducts();

  Future<List<DeliveryZone>> fetchZones();

  Future<List<Order>> fetchOrders();

  /// Gas parts and household extras sold with (or without) a refill.
  Future<List<ShopItem>> fetchShopItems();

  Future<Order> createOrder(Order draft);

  /// Recovers an order after a reinstall using the short code and the phone
  /// stored on it. Returns null on a mismatch or when unsupported.
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async =>
      null;

  /// The customer confirms a phone-call delivery from the tracking screen.
  /// The database refuses it before `en_route`, so it cannot skip dispatch.
  Future<void> confirmDelivery(String orderId) async {}

  /// Calls off an order the customer still owns. The database refuses once
  /// dispatch has started and puts reserved stock back.
  Future<void> cancelOrder(String orderId) async {}

  /// Records the one review a delivered order gets. The database refuses a
  /// second review, an order that is not delivered, or someone else's order;
  /// the depot and rider averages move as a side effect.
  Future<void> submitReview({
    required String orderId,
    required int depotRating,
    int? riderRating,
    String? comment,
  }) async {}
}

/// Why a review was refused. The database owns the rule; the UI only explains
/// the one outcome worth its own message.
class ReviewException implements Exception {
  const ReviewException({this.alreadyReviewed = false});

  /// This order already carries its review.
  final bool alreadyReviewed;

  @override
  String toString() => 'ReviewException(alreadyReviewed: $alreadyReviewed)';
}

/// Release fallback when Supabase could not be reached at startup.
///
/// Every call fails, so [AppState] resolves into its offline state and shows
/// the saved snapshot instead of demo products.
class UnavailableGasRepository extends GasRepository {
  const UnavailableGasRepository();

  Never _offline() => throw StateError('GazDirect is offline');

  @override
  Future<List<GasProduct>> fetchProducts() async => _offline();

  @override
  Future<List<DeliveryZone>> fetchZones() async => _offline();

  @override
  Future<List<Order>> fetchOrders() async => _offline();

  @override
  Future<List<ShopItem>> fetchShopItems() async => _offline();

  @override
  Future<Order> createOrder(Order draft) async => _offline();

  @override
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async =>
      _offline();

  @override
  Future<void> confirmDelivery(String orderId) async => _offline();

  @override
  Future<void> submitReview({
    required String orderId,
    required int depotRating,
    int? riderRating,
    String? comment,
  }) async =>
      _offline();
}

class MockGasRepository extends GasRepository {
  const MockGasRepository();

  @override
  Future<List<GasProduct>> fetchProducts() async => demoProducts;

  @override
  Future<List<DeliveryZone>> fetchZones() async => demoZones;

  @override
  Future<List<Order>> fetchOrders() async => List.of(demoOrders);

  @override
  Future<List<ShopItem>> fetchShopItems() async => demoShopItems;

  @override
  Future<Order> createOrder(Order draft) async => draft;

  @override
  Future<Order?> recoverOrder({
    required String code,
    required String phone,
  }) async {
    final normalized = PaymentPhone.normalize(phone);
    if (normalized.length != 9) return null;
    final wanted = code.trim().toUpperCase();
    for (final order in demoOrders) {
      if (order.code.toUpperCase() != wanted) continue;
      if (PaymentPhone.normalize(order.customerPhone) == normalized) {
        return order;
      }
    }
    return null;
  }

  @override
  Future<void> confirmDelivery(String orderId) async {}
}
