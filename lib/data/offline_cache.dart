import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/delivery_zone.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../models/shop_item.dart';

/// Last successful catalogue/order snapshot, kept for offline launches.
///
/// This is real server data, never the demo fixtures: it is written only when
/// the app is not in demo mode, so a release build can show yesterday's prices
/// and orders without inventing any.
class OfflineSnapshot {
  const OfflineSnapshot({
    required this.products,
    required this.zones,
    required this.shopItems,
    required this.orders,
  });

  final List<GasProduct> products;
  final List<DeliveryZone> zones;
  final List<ShopItem> shopItems;
  final List<Order> orders;

  Map<String, dynamic> toJson() => {
        'products': [for (final product in products) product.toJson()],
        'zones': [for (final zone in zones) zone.toJson()],
        // The item's own JSON keeps `image_url` and `category`, so a release
        // launch offline still shows the right photo and grouping.
        'shop_items': [for (final item in shopItems) item.toJson()],
        'orders': [for (final order in orders) order.toJson()],
      };

  factory OfflineSnapshot.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(Object? value) => [
          for (final row in (value is List ? value : const []))
            if (row is Map) Map<String, dynamic>.from(row),
        ];

    return OfflineSnapshot(
      products: [for (final row in rows(json['products'])) GasProduct.fromJson(row)],
      zones: [for (final row in rows(json['zones'])) DeliveryZone.fromJson(row)],
      shopItems: [
        for (final row in rows(json['shop_items'])) ShopItem.fromJson(row),
      ],
      orders: [
        for (final row in rows(json['orders']))
          if (row['id'] is String) Order.fromJson(row),
      ],
    );
  }
}

/// Persists [OfflineSnapshot] in shared preferences (a few KB of JSON).
class OfflineCache {
  const OfflineCache._();

  static const String storageKey = 'gazdirect.offline_snapshot.v1';

  static Future<OfflineSnapshot?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return OfflineSnapshot.fromJson(Map<String, dynamic>.from(decoded));
    } catch (error) {
      debugPrint('GazDirect: offline cache not restored ($error)');
      return null;
    }
  }

  /// Drops the snapshot, so a deleted account's orders cannot reappear on the
  /// next offline launch.
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (error) {
      debugPrint('GazDirect: offline cache not cleared ($error)');
    }
  }

  static Future<void> save(OfflineSnapshot snapshot) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(snapshot.toJson()));
    } catch (error) {
      debugPrint('GazDirect: offline cache not saved ($error)');
    }
  }
}
