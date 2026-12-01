import 'package:flutter/material.dart';

/// Row shape for the `gas_products` table.
class GasProduct {
  const GasProduct({
    required this.id,
    required this.brand,
    required this.sizeKg,
    required this.priceFcfa,
    required this.accentValue,
    required this.cylinderValue,
    this.newCylinderPriceFcfa,
    this.isLastOrdered = false,
    this.isAvailable = true,
    this.distributorId = '',
  });

  final String id;

  /// `gas_products.distributor_id`: the depot that sells this cylinder.
  final String distributorId;
  final String brand;
  final double sizeKg;
  final int priceFcfa;

  /// `gas_products.new_cylinder_price_fcfa`: what a brand-new cylinder plus
  /// gas costs, or null when the depot only refills.
  final int? newCylinderPriceFcfa;

  /// Hex ARGB ints, so the model stays plain data for Supabase.
  final int accentValue;
  final int cylinderValue;
  final bool isLastOrdered;

  /// `gas_products.is_available`; the customer catalogue only shows true rows,
  /// the Admin Panel shows both.
  final bool isAvailable;

  Color get accent => Color(accentValue);
  Color get cylinder => Color(cylinderValue);

  String get sizeLabel {
    final size = sizeKg == sizeKg.roundToDouble()
        ? sizeKg.toStringAsFixed(0)
        : sizeKg.toStringAsFixed(1);
    return '$size KG';
  }

  String get title => '$brand ($sizeLabel)';

  factory GasProduct.fromJson(Map<String, dynamic> json) => GasProduct(
    id: json['id'] as String,
    brand: json['brand'] as String,
    sizeKg: (json['size_kg'] as num).toDouble(),
    priceFcfa: (json['price_fcfa'] as num).toInt(),
    newCylinderPriceFcfa: (json['new_cylinder_price_fcfa'] as num?)?.toInt(),
    accentValue: json['accent_color'] as int? ?? 0xFFFF5A1F,
    cylinderValue: json['cylinder_color'] as int? ?? 0xFF1C6DD0,
    isLastOrdered: json['is_last_ordered'] as bool? ?? false,
    isAvailable: json['is_available'] as bool? ?? true,
    distributorId: json['distributor_id'] as String? ?? '',
  );

  GasProduct copyWith({
    int? priceFcfa,
    bool? isAvailable,
    int? newCylinderPriceFcfa,
  }) => GasProduct(
    id: id,
    brand: brand,
    sizeKg: sizeKg,
    priceFcfa: priceFcfa ?? this.priceFcfa,
    accentValue: accentValue,
    cylinderValue: cylinderValue,
    newCylinderPriceFcfa: newCylinderPriceFcfa ?? this.newCylinderPriceFcfa,
    isLastOrdered: isLastOrdered,
    isAvailable: isAvailable ?? this.isAvailable,
    distributorId: distributorId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'brand': brand,
    'size_kg': sizeKg,
    'price_fcfa': priceFcfa,
    'new_cylinder_price_fcfa': newCylinderPriceFcfa,
    'accent_color': accentValue,
    'cylinder_color': cylinderValue,
    'is_last_ordered': isLastOrdered,
    'is_available': isAvailable,
    'distributor_id': distributorId,
  };
}

const List<GasProduct> demoProducts = [
  GasProduct(
    id: 'tradex-12-5',
    brand: 'Tradex',
    sizeKg: 12.5,
    priceFcfa: 7900,
    accentValue: 0xFF1C6DD0,
    cylinderValue: 0xFF1C6DD0,
    isLastOrdered: true,
  ),
  GasProduct(
    id: 'bocom-12-5',
    brand: 'Bocom',
    sizeKg: 12.5,
    priceFcfa: 6500,
    accentValue: 0xFF12A150,
    cylinderValue: 0xFF12A150,
  ),
  GasProduct(
    id: 'total-12-5',
    brand: 'Total',
    sizeKg: 12.5,
    priceFcfa: 7900,
    accentValue: 0xFFE23A2E,
    cylinderValue: 0xFFE23A2E,
  ),
  GasProduct(
    id: 'tradex-6',
    brand: 'Tradex',
    sizeKg: 6,
    priceFcfa: 4500,
    accentValue: 0xFF1C6DD0,
    cylinderValue: 0xFF0E4C99,
  ),
];
