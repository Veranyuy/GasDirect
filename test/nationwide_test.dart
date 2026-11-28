import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/models/admin_sales.dart';
import 'package:gazdirect/models/delivery_zone.dart';
import 'package:gazdirect/models/order.dart';
import 'package:gazdirect/models/payment_method.dart';
import 'package:gazdirect/utils/zone_coverage.dart';

DeliveryZone _zone(
  String name,
  String city,
  double latitude,
  double longitude, {
  int fee = 1000,
}) =>
    DeliveryZone(
      id: name,
      name: name,
      city: city,
      feeFcfa: fee,
      latitude: latitude,
      longitude: longitude,
    );

Order _order({
  required String id,
  required String city,
  required int total,
  OrderStatus status = OrderStatus.delivered,
  String? zone,
}) =>
    Order(
      id: id,
      productId: 'gas-1',
      brand: 'Tradex',
      sizeKg: 12.5,
      quantity: 1,
      unitPriceFcfa: total,
      deliveryFeeFcfa: 0,
      zoneName: zone ?? city,
      landmark: 'Test landmark',
      latitude: 4.05,
      longitude: 9.70,
      paymentMethod: PaymentMethod.cashOnDelivery,
      status: status,
      createdAt: DateTime(2026, 11, 28, 9),
      city: city,
    );

void main() {
  final zones = [
    _zone('Bonapriso, Douala', 'Douala', 4.0230, 9.7080),
    _zone('Bastos, Yaoundé', 'Yaoundé', 3.8900, 11.5100),
    // Legacy row without a stored city; the name carries it.
    _zone('Molyko, Buea', '', 4.1480, 9.2930),
  ];

  test('zonesForCity returns only the chosen city zones', () {
    expect(
      zonesForCity(zones, 'Douala').map((zone) => zone.id),
      ['Bonapriso, Douala'],
    );
    expect(
      zonesForCity(zones, ' yaoundé ').map((zone) => zone.id),
      ['Bastos, Yaoundé'],
    );
    expect(
      zonesForCity(zones, 'Buea').map((zone) => zone.id),
      ['Molyko, Buea'],
    );
    expect(zonesForCity(zones, 'Kribi'), isEmpty);
  });

  test('zoneForPin prices the nearest zone and rejects a far pin', () {
    final douala = zonesForCity(zones, 'Douala');
    expect(
      zoneForPin(douala, 4.0300, 9.7100)?.id,
      'Bonapriso, Douala',
    );
    // A Buea pin cannot be priced with a Douala zone.
    expect(zoneForPin(douala, 4.1480, 9.2930), isNull);
  });

  test('map captions name the zones around the order, nearest first', () {
    final douala = [
      _zone('Bonapriso, Douala', 'Douala', 4.0230, 9.7080),
      _zone('Makepe, Douala', 'Douala', 4.0720, 9.7450),
      _zone('Bali, Douala', 'Douala', 4.0510, 9.6900),
      // A legacy row whose name carries its city.
      _zone('Molyko, Buea', '', 4.1480, 9.2930),
    ];

    expect(
      neighbourhoodLabelsNear(
        zonesForCity(douala, 'Douala'),
        4.0500,
        9.7000,
        limit: 2,
      ),
      ['Bali', 'Bonapriso'],
    );
    // A city without zones gets no captions, never the launch city's names.
    expect(
      neighbourhoodLabelsNear(
        zonesForCity(douala, 'Kribi'),
        2.9400,
        9.9100,
      ),
      isEmpty,
    );
  });

  test('AdminSales groups every city with sales, biggest revenue first', () {
    final now = DateTime(2026, 11, 28, 15);
    final sales = AdminSales.from([
            _order(id: 'a', city: 'Douala', total: 9000),
      _order(id: 'b', city: 'Yaoundé', total: 12000),
      _order(id: 'c', city: 'douala', total: 3000),
      _order(
        id: 'd',
        city: 'Buea',
        total: 8000,
        status: OrderStatus.cancelled,
      ),
      _order(
        id: 'e',
        city: 'Yaoundé',
        total: 7000,
        status: OrderStatus.enRoute,
      ),
    ], now);

    // The cancelled order is not part of the day's trading, so it is neither
    // in the volume KPI nor on a city card.
    expect(sales.ordersCount, 4);
    expect(sales.deliveredCount, 3);
    expect(sales.revenueFcfa, 9000 + 12000 + 3000 + 7000);
    // Cards and KPIs describe the same orders, so they add up exactly.
    expect(
      sales.cities.fold<int>(0, (sum, city) => sum + city.orders),
      sales.ordersCount,
    );
    expect(
      sales.cities.fold<int>(0, (sum, city) => sum + city.revenueFcfa),
      sales.revenueFcfa,
    );
    expect(
      sales.cities.map((city) => city.city),
      ['Yaoundé', 'Douala'],
    );
    expect(sales.cities.first.orders, 2);
    expect(sales.cities.first.revenueFcfa, 19000);
    expect(sales.cities.last.revenueFcfa, 12000);
  });

  test('AdminSales finds the town of an order saved before cities were stored',
      () {
    final now = DateTime(2026, 11, 28, 15);
    final sales = AdminSales.from([
      _order(id: 'a', city: '', total: 5000, zone: 'Bonapriso, Douala'),
      _order(id: 'b', city: 'Douala', total: 4000, zone: 'Bali, Douala'),
    ], now);

    expect(sales.ordersCount, 2);
    expect(sales.cities.single.city, 'Douala');
    expect(sales.cities.single.orders, 2);
    expect(sales.cities.single.revenueFcfa, 9000);
  });
}
