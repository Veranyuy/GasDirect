/// Lifecycle of the `orders.payment_status` column.
///
/// Guests never write it: the server moves pending → processing → paid/failed.
enum PaymentStatus {
  pending('pending'),
  processing('processing'),
  paid('paid'),
  failed('failed');

  const PaymentStatus(this.id);

  /// Value stored in `orders.payment_status`.
  final String id;

  static PaymentStatus fromId(String? id) => switch (id) {
        'processing' => processing,
        'paid' => paid,
        'failed' => failed,
        _ => pending,
      };
}
