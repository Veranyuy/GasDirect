import '../models/order.dart';

/// One city's share of the day's trading, grouped from the order rows.
class CitySales {
  const CitySales({
    required this.city,
    required this.orders,
    required this.revenueFcfa,
  });

  /// The city as it was saved on the first order of the day.
  final String city;
  final int orders;
  final int revenueFcfa;
}

/// Today's trading figures for the Admin Panel's Sales tab.
///
/// Kept as pure data so the KPI maths is testable without a database: cancelled
/// orders are excluded from revenue but still counted in the day's volume.
class AdminSales {
  const AdminSales({
    required this.ordersCount,
    required this.deliveredCount,
    required this.revenueFcfa,
    required this.cities,
  });

  final int ordersCount;
  final int deliveredCount;
  final int revenueFcfa;

  /// Every city with a sale today, biggest revenue first. Nothing is
  /// hardcoded, so a depot in Douala, Yaoundé or any other town appears as
  /// soon as it takes an order.
  final List<CitySales> cities;

  static const AdminSales empty = AdminSales(
    ordersCount: 0,
    deliveredCount: 0,
    revenueFcfa: 0,
    cities: [],
  );

  /// Figures for the calendar day containing [now], in the device's time zone.
  factory AdminSales.from(List<Order> orders, DateTime now) {
    var count = 0;
    var delivered = 0;
    var revenue = 0;
    final byCity = <String, CitySales>{};

    for (final order in orders) {
      if (!_sameDay(order.createdAt.toLocal(), now.toLocal())) continue;
      count++;

      if (order.status == OrderStatus.delivered) delivered++;
      if (order.status == OrderStatus.cancelled) continue;

      revenue += order.totalFcfa;
      final city = order.city.trim();
      if (city.isEmpty) continue;
      final key = city.toLowerCase();
      final current = byCity[key];
      byCity[key] = CitySales(
        city: current?.city ?? city,
        orders: (current?.orders ?? 0) + 1,
        revenueFcfa: (current?.revenueFcfa ?? 0) + order.totalFcfa,
      );
    }

    final cities = byCity.values.toList()
      ..sort((a, b) {
        final byRevenue = b.revenueFcfa.compareTo(a.revenueFcfa);
        if (byRevenue != 0) return byRevenue;
        final byOrders = b.orders.compareTo(a.orders);
        return byOrders != 0 ? byOrders : a.city.compareTo(b.city);
      });

    return AdminSales(
      ordersCount: count,
      deliveredCount: delivered,
      revenueFcfa: revenue,
      cities: cities,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
