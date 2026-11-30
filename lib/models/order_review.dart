/// One customer's verdict on a delivered order.
///
/// The database keeps exactly one per order (`order_reviews.order_id` is
/// unique), so holding one is also what marks the order as reviewed.
class OrderReview {
  const OrderReview({
    required this.depotRating,
    this.riderRating,
    this.comment = '',
    this.createdAt,
  });

  /// 1–5 stars for the depot that fulfilled the order.
  final int depotRating;

  /// 1–5 stars for the rider, when one carried the delivery.
  final int? riderRating;

  /// Optional note, at most 500 characters server-side.
  final String comment;

  final DateTime? createdAt;

  /// Reads the object PostgREST embeds for `order_reviews`, or a list holding
  /// that single row, and null when the order has not been reviewed.
  static OrderReview? fromJson(Object? json) {
    final map = switch (json) {
      Map<String, dynamic> value => value,
      List<dynamic> list when list.isNotEmpty && list.first is Map =>
        Map<String, dynamic>.from(list.first as Map),
      _ => null,
    };
    if (map == null) return null;
    final depot = (map['depot_rating'] as num?)?.toInt();
    if (depot == null) return null;
    return OrderReview(
      depotRating: depot,
      riderRating: (map['rider_rating'] as num?)?.toInt(),
      comment: map['comment'] as String? ?? '',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'depot_rating': depotRating,
    'rider_rating': riderRating,
    'comment': comment,
    'created_at': createdAt?.toIso8601String(),
  };
}
