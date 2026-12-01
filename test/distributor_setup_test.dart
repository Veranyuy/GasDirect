import 'package:flutter_test/flutter_test.dart';
import 'package:gazdirect/models/distributor_setup.dart';
import 'package:gazdirect/models/gas_product.dart';

void main() {
  const tradex = SetupCylinder(
    brand: 'Tradex',
    sizeKg: 12.5,
    refillPriceFcfa: 7900,
  );
  const molyko = SetupZone(neighborhood: 'Molyko', feeFcfa: 800);

  group('DistributorSetup', () {
    test('is ready only with a priced cylinder and a delivery zone', () {
      expect(const DistributorSetup().isReady, isFalse);
      expect(const DistributorSetup(cylinders: [tradex]).isReady, isFalse);
      expect(const DistributorSetup(zones: [molyko]).isReady, isFalse);
      expect(
        const DistributorSetup(cylinders: [tradex], zones: [molyko]).isReady,
        isTrue,
      );
    });

    test('a cylinder sends its refill and optional new-cylinder price', () {
      expect(tradex.toJson()['brand'], 'Tradex');
      expect(tradex.toJson()['size_kg'], 12.5);
      expect(tradex.toJson()['refill_price_fcfa'], 7900);
      // A depot that only refills sends no new-cylinder price.
      expect(tradex.toJson()['new_cylinder_price_fcfa'], isNull);

      const withNew = SetupCylinder(
        brand: 'Total',
        sizeKg: 6,
        refillPriceFcfa: 4500,
        newCylinderPriceFcfa: 18000,
      );
      expect(withNew.toJson()['new_cylinder_price_fcfa'], 18000);
    });

    test('a zone carries its fee and optional pinned coordinates', () {
      expect(molyko.neighborhood, 'Molyko');
      expect(molyko.feeFcfa, 800);
      expect(molyko.latitude, isNull);
      expect(molyko.longitude, isNull);

      const pinned = SetupZone(
        neighborhood: 'Molyko',
        feeFcfa: 800,
        latitude: 4.148,
        longitude: 9.293,
      );
      expect(pinned.latitude, 4.148);
      expect(pinned.longitude, 9.293);
    });
  });

  group('new cylinder price', () {
    const product = GasProduct(
      id: 'gas-1',
      brand: 'Tradex',
      sizeKg: 12.5,
      priceFcfa: 7900,
      accentValue: 0xFF1C6DD0,
      cylinderValue: 0xFF1C6DD0,
    );

    GasProduct parsed({int? newCylinderPrice}) => GasProduct.fromJson({
      'id': 'gas-1',
      'brand': 'Tradex',
      'size_kg': 12.5,
      'price_fcfa': 7900,
      'new_cylinder_price_fcfa': newCylinderPrice,
    });

    test('reads the database column', () {
      expect(parsed(newCylinderPrice: 21000).newCylinderPriceFcfa, 21000);
      // A depot that only refills leaves the column null.
      expect(parsed().newCylinderPriceFcfa, isNull);
    });

    test('copies the new-cylinder price onto the catalogue row', () {
      final priced = product.copyWith(newCylinderPriceFcfa: 21000);
      expect(priced.newCylinderPriceFcfa, 21000);
      expect(priced.priceFcfa, 7900);
    });

    test('writes the database column only when it is set', () {
      expect(product.toJson()['new_cylinder_price_fcfa'], isNull);
      expect(
        product
            .copyWith(newCylinderPriceFcfa: 21000)
            .toJson()['new_cylinder_price_fcfa'],
        21000,
      );
    });
  });
}
