import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/data/order_mapper.dart';

Map<String, dynamic> _row({bool? isAvailable}) => {
      'id': '11111111-1111-4111-8111-111111111102',
      'brand': 'SCTM',
      'weight_kg': 12.5,
      'refill_price_fcfa': 8000,
      'accent_hex': '#B0202F',
      'sort_order': 2,
      'is_available': ?isAvailable,
    };

void main() {
  test('a hidden catalogue row keeps is_available false', () {
    // The customer query filters these out, but the Admin Panel loads every
    // row and its availability switch must reflect the stored value.
    final product = gasProductFromRow(_row(isAvailable: false));

    expect(product.isAvailable, isFalse);
    expect(product.brand, 'SCTM');
    expect(product.priceFcfa, 8000);
  });

  test('an available row, or one without the column, reads as available', () {
    expect(gasProductFromRow(_row(isAvailable: true)).isAvailable, isTrue);
    expect(gasProductFromRow(_row()).isAvailable, isTrue);
  });
}
