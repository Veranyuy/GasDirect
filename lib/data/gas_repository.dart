import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/shop_item.dart';

/// Data boundary for the app. Swap [MockGasRepository] for a Supabase-backed
/// implementation (tables: gas_products, delivery_zones, riders, orders)
/// without touching the screens.
abstract class GasRepository {
  Future<List<GasProduct>> fetchProducts();

  Future<List<DeliveryZone>> fetchZones();

  Future<List<Order>> fetchOrders();

  /// Gas parts and household extras sold with (or without) a refill.
  Future<List<ShopItem>> fetchShopItems();

  Future<Order> createOrder(Order draft);
}

/// Release fallback when Supabase could not be reached at startup.
///
/// Every call fails, so [AppState] resolves into its offline state and shows
/// the saved snapshot instead of demo products.
class UnavailableGasRepository implements GasRepository {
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
}

class MockGasRepository implements GasRepository {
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
}
