import 'gas_product.dart';
import 'order_review.dart';
import 'payment_method.dart';
import 'payment_status.dart';
import 'rider.dart';
import 'shop_item.dart';

/// Lifecycle used by the `orders.order_status` column.
///
/// Dispatch moves strictly forward:
/// confirming → picked_up → en_route → arrived → delivered.
enum OrderStatus {
  pending('pending', 0),
  confirmed('confirming', 1),
  pickedUp('picked_up', 2),
  enRoute('en_route', 3),
  arrived('arrived', 4),
  delivered('delivered', 5),
  cancelled('cancelled', -1);

  const OrderStatus(this.id, this.step);

  /// Value stored in `orders.order_status`.
  final String id;

  /// Position on the delivery journey (0 before confirmation, -1 cancelled).
  final int step;

  /// The five steps shown on the tracking progress rail.
  static const List<OrderStatus> journey = [
    OrderStatus.confirmed,
    OrderStatus.pickedUp,
    OrderStatus.enRoute,
    OrderStatus.arrived,
    OrderStatus.delivered,
  ];

  bool get isActive =>
      this != OrderStatus.delivered && this != OrderStatus.cancelled;

  bool get isClosed => !isActive;

  /// Next step dispatch may move to, or null once closed/delivered.
  OrderStatus? get next {
    if (!isActive) return null;
    final index = journey.indexOf(this);
    if (index < 0) return journey.first;
    return index + 1 < journey.length ? journey[index + 1] : null;
  }

  static OrderStatus fromId(String? id) => switch (id) {
        'pending' => pending,
        'confirming' || 'confirmed' => confirmed,
        'picked_up' => pickedUp,
        'en_route' || 'on_the_way' || 'in_transit' => enRoute,
        'arrived' => arrived,
        'delivered' => delivered,
        'cancelled' => cancelled,
        _ => pending,
      };
}

/// The customer-facing `GD-XXXXXX` short code for an order id.
String orderCodeFor(String id) {
  if (id.startsWith('GD-')) return id;
  final compact = id.replaceAll('-', '');
  final short = compact.length >= 6 ? compact.substring(0, 6) : compact;
  return 'GD-${short.toUpperCase()}';
}

/// Row shape for the `orders` table.
class Order {
  const Order({
    required this.id,
    required this.productId,
    required this.brand,
    required this.sizeKg,
    required this.quantity,
    required this.unitPriceFcfa,
    required this.deliveryFeeFcfa,
    required this.zoneName,
    required this.landmark,
    required this.latitude,
    required this.longitude,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.deliveredAt,
    this.paymentStatus = PaymentStatus.pending,
    this.customerPhone = '',
    this.customerName = '',
    this.riderId,
    this.rider,
    this.accessories = const [],
    this.city = '',
    this.rawStatus = '',
    this.isTracked = true,
    this.distributorId = '',
    this.review,
    this.declineCode = '',
    this.declineNote = '',
    this.declinedAt,
  });

  final String id;
  final String productId;
  final String brand;
  final double sizeKg;
  final int quantity;
  final int unitPriceFcfa;
  final int deliveryFeeFcfa;
  final String zoneName;
  final String landmark;
  final double latitude;
  final double longitude;
  final PaymentMethod paymentMethod;
  final OrderStatus status;
  final DateTime createdAt;

  /// `orders.delivered_at`, stamped by the database when the delivery closes.
  ///
  /// Cash is reconciled on the day the order was delivered, not the day it was
  /// placed: an order created at 23:50 and delivered at 00:10 belongs to the new
  /// day, whose handover still has to account for it. Null until delivered, and
  /// for rows that predate the column.
  final DateTime? deliveredAt;

  /// Server-owned payment state (`orders.payment_status`).
  final PaymentStatus paymentStatus;

  /// Contact/wallet number used for delivery and order recovery.
  final String customerPhone;

  /// Name claimed on the account, shown to the assigned rider. Empty when the
  /// order was placed as a guest without a name.
  final String customerName;

  /// `orders.rider_id`; kept even when the rider payload is fetched through
  /// the privacy-safe RPC instead of an embedded join.
  final String? riderId;
  final Rider? rider;

  /// Shop extras delivered with this order, priced by the server on insert.
  final List<AccessoryLine> accessories;

  /// `orders.city`, used by the admin queue and the city sales split.
  final String city;

  /// The stored `orders.order_status` string. [status] folds `confirming` and
  /// `confirmed` together for the customer journey, so the admin queue keeps
  /// the raw value to know whether an order still needs confirming.
  final String rawStatus;

  /// `orders.is_tracked`. False for a phone-call-only delivery: the customer
  /// sees a status card with the rider's phone number instead of a live map.
  final bool isTracked;

  /// `orders.distributor_id`: the depot that fulfils this order.
  final String distributorId;

  /// The customer's review, once they have rated this delivery. The database
  /// allows one review per order, so a non-null value means "already rated".
  final OrderReview? review;

  /// `orders.decline_code`: the fixed reason the depot gave when it turned the
  /// order down. Empty for every order the depot did not decline.
  final String declineCode;

  /// `orders.decline_note`: the depot's own words, for the `other` reason.
  final String declineNote;

  /// `orders.declined_at`: when the order was declined.
  final DateTime? declinedAt;

  bool get needsConfirmation =>
      rawStatus == 'confirming' || rawStatus == 'pending';

  /// The order still waits for its depot to accept or decline it. Checkout
  /// writes `confirming`; the depot's answer moves it on.
  bool get awaitingDepot => rawStatus == 'pending' || rawStatus == 'confirming';

  /// The depot accepted the order, so a rider can now be dispatched.
  bool get acceptedByDepot =>
      rawStatus == 'confirmed' ||
      (!awaitingDepot && status.step >= OrderStatus.pickedUp.step);

  /// The depot turned the order down: it is cancelled with a recorded reason,
  /// and the customer is pointed at another depot.
  bool get depotDeclined => declineCode.isNotEmpty;

  /// True when the order includes a cylinder refill. Accessories-only orders
  /// carry no gas product and a quantity of 0.
  bool get hasGas => productId.isNotEmpty && quantity > 0;

  /// The customer may still call the order off: the depot has not started the
  /// delivery. Mirrors the window `cancel_order()` enforces server-side.
  bool get customerCanCancel =>
      status == OrderStatus.pending || status == OrderStatus.confirmed;

  /// True only for a delivered order that still has a depot to rate and has
  /// not been reviewed yet.
  bool get canReview =>
      status == OrderStatus.delivered &&
      review == null &&
      distributorId.isNotEmpty;

  int get gasSubtotalFcfa => unitPriceFcfa * quantity;

  int get accessoriesTotalFcfa =>
      accessories.fold(0, (sum, line) => sum + line.totalFcfa);

  int get subtotalFcfa => gasSubtotalFcfa + accessoriesTotalFcfa;
  int get totalFcfa => subtotalFcfa + deliveryFeeFcfa;

  String get itemLabel => '$brand (${sizeKg.toStringAsFixed(1)} KG) x$quantity';

  /// Short human-readable reference. Supabase rows use UUID primary keys.
  String get code => orderCodeFor(id);

  /// Merge a realtime update without losing the rest of the row snapshot.
  Order copyWith({
    OrderStatus? status,
    DateTime? deliveredAt,
    PaymentStatus? paymentStatus,
    Rider? rider,
    String? riderId,
    String? rawStatus,
    String? city,
    bool? isTracked,
    String? distributorId,
    OrderReview? review,
    String? declineCode,
    String? declineNote,
    DateTime? declinedAt,
  }) =>
      Order(
        id: id,
        productId: productId,
        brand: brand,
        sizeKg: sizeKg,
        quantity: quantity,
        unitPriceFcfa: unitPriceFcfa,
        deliveryFeeFcfa: deliveryFeeFcfa,
        zoneName: zoneName,
        landmark: landmark,
        latitude: latitude,
        longitude: longitude,
        paymentMethod: paymentMethod,
        status: status ?? this.status,
        createdAt: createdAt,
        deliveredAt: deliveredAt ?? this.deliveredAt,
        paymentStatus: paymentStatus ?? this.paymentStatus,
        customerPhone: customerPhone,
        customerName: customerName,
        city: city ?? this.city,
        rawStatus: rawStatus ?? this.rawStatus,
        isTracked: isTracked ?? this.isTracked,
        distributorId: distributorId ?? this.distributorId,
        riderId: riderId ?? this.riderId,
        rider: rider ?? this.rider,
        review: review ?? this.review,
        declineCode: declineCode ?? this.declineCode,
        declineNote: declineNote ?? this.declineNote,
        declinedAt: declinedAt ?? this.declinedAt,
        accessories: accessories,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'product_id': productId,
        'quantity': quantity,
        'unit_price_fcfa': unitPriceFcfa,
        'delivery_fee_fcfa': deliveryFeeFcfa,
        'zone_name': zoneName,
        'landmark': landmark,
        'latitude': latitude,
        'longitude': longitude,
        'payment_method': paymentMethod.id,
        'payment_status': paymentStatus.id,
        'customer_phone': customerPhone,
        'customer_name': customerName,
        'city': city,
        'raw_status': rawStatus,
        'is_tracked': isTracked,
        'distributor_id': distributorId,
        'status': status.id,
        'created_at': createdAt.toIso8601String(),
        'delivered_at': deliveredAt?.toIso8601String(),
        'rider_id': riderId ?? rider?.id,
        'review': review?.toJson(),
        'decline_code': declineCode,
        'decline_note': declineNote,
        'declined_at': declinedAt?.toIso8601String(),
        'accessory_items': [
          for (final line in accessories) line.toSnapshot(),
        ],
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        id: json['id'] as String,
        productId: json['product_id'] as String,
        brand: json['brand'] as String? ?? 'Tradex',
        sizeKg: (json['size_kg'] as num?)?.toDouble() ?? 12.5,
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        unitPriceFcfa: (json['unit_price_fcfa'] as num).toInt(),
        deliveryFeeFcfa: (json['delivery_fee_fcfa'] as num).toInt(),
        zoneName: json['zone_name'] as String? ?? 'Molyko, Buea',
        landmark: json['landmark'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 4.148,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 9.293,
        paymentMethod: PaymentMethod.fromId(json['payment_method'] as String?),
        status: OrderStatus.fromId(json['status'] as String?),
        paymentStatus: PaymentStatus.fromId(json['payment_status'] as String?),
        customerPhone: json['customer_phone'] as String? ?? '',
        customerName: json['customer_name'] as String? ?? '',
        city: json['city'] as String? ?? '',
        rawStatus: json['raw_status'] as String? ?? '',
        isTracked: json['is_tracked'] as bool? ?? true,
        distributorId: json['distributor_id'] as String? ?? '',
        riderId: json['rider_id'] as String?,
        review: OrderReview.fromJson(json['review']),
        declineCode: json['decline_code'] as String? ?? '',
        declineNote: json['decline_note'] as String? ?? '',
        declinedAt: DateTime.tryParse(json['declined_at'] as String? ?? ''),
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '') ??
                DateTime.now(),
        deliveredAt: DateTime.tryParse(json['delivered_at'] as String? ?? ''),
        rider: json['rider'] is Map<String, dynamic>
            ? Rider.fromJson(json['rider'] as Map<String, dynamic>)
            : null,
        accessories: accessoryLinesFromJson(json['accessory_items']),
      );
}

final List<Order> demoOrders = [
  Order(
    id: 'GD-2418',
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
    paymentMethod: PaymentMethod.mtnMomo,
    status: OrderStatus.pickedUp,
    paymentStatus: PaymentStatus.paid,
    customerPhone: '671234567',
    city: 'Buea',
    createdAt: DateTime(2026, 11, 19, 18, 42),
    rider: demoRider,
  ),
  Order(
    id: 'GD-2377',
    productId: 'bocom-12-5',
    brand: 'Bocom',
    sizeKg: 12.5,
    quantity: 1,
    unitPriceFcfa: 6500,
    deliveryFeeFcfa: 800,
    zoneName: 'Molyko Zone',
    landmark: "Bong's Hostel, 2nd floor, black gate",
    latitude: 4.148,
    longitude: 9.293,
    paymentMethod: PaymentMethod.cashOnDelivery,
    status: OrderStatus.delivered,
    paymentStatus: PaymentStatus.paid,
    city: 'Buea',
    createdAt: DateTime(2026, 11, 12, 9, 5),
  ),
];

/// A ready-to-place cart line used by the checkout screen.
class CartLine {
  const CartLine({required this.product, this.quantity = 1});

  final GasProduct product;
  final int quantity;

  int get subtotalFcfa => product.priceFcfa * quantity;
}
