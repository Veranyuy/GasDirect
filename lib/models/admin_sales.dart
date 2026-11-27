import '../models/order.dart';

/// Today's trading figures for the Admin Panel's Sales tab.
///
/// Kept as pure data so the KPI maths is testable without a database: cancelled
/// orders are excluded from revenue but still counted in the day's volume.
class AdminSales {
  const AdminSales({
    required this.ordersCount,
    required this.deliveredCount,
    required this.revenueFcfa,
    required this.bueaOrders,
    required this.limbeOrders,
    required this.bueaRevenueFcfa,
    required this.limbeRevenueFcfa,
  });

  final int ordersCount;
  final int deliveredCount;
  final int revenueFcfa;
  final int bueaOrders;
  final int limbeOrders;
  final int bueaRevenueFcfa;
  final int limbeRevenueFcfa;

  static const AdminSales empty = AdminSales(
    ordersCount: 0,
    deliveredCount: 0,
    revenueFcfa: 0,
    bueaOrders: 0,
    limbeOrders: 0,
    bueaRevenueFcfa: 0,
    limbeRevenueFcfa: 0,
  );

  /// Figures for the calendar day containing [now], in the device's time zone.
  factory AdminSales.from(List<Order> orders, DateTime now) {
    var count = 0;
    var delivered = 0;
    var revenue = 0;
    var bueaOrders = 0;
    var limbeOrders = 0;
    var bueaRevenue = 0;
    var limbeRevenue = 0;

    for (final order in orders) {
      if (!_sameDay(order.createdAt.toLocal(), now.toLocal())) continue;
      count++;

      final isBuea = order.city.toLowerCase() == 'buea';
      final isLimbe = order.city.toLowerCase() == 'limbe';
      if (isBuea) {
        bueaOrders++;
      } else if (isLimbe) {
        limbeOrders++;
      }

      if (order.status == OrderStatus.delivered) delivered++;
      if (order.status == OrderStatus.cancelled) continue;

      revenue += order.totalFcfa;
      if (isBuea) {
        bueaRevenue += order.totalFcfa;
      } else if (isLimbe) {
        limbeRevenue += order.totalFcfa;
      }
    }

    return AdminSales(
      ordersCount: count,
      deliveredCount: delivered,
      revenueFcfa: revenue,
      bueaOrders: bueaOrders,
      limbeOrders: limbeOrders,
      bueaRevenueFcfa: bueaRevenue,
      limbeRevenueFcfa: limbeRevenue,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
