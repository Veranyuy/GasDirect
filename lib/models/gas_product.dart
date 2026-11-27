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
    this.isLastOrdered = false,
  });

  final String id;
  final String brand;
  final double sizeKg;
  final int priceFcfa;

  /// Hex ARGB ints, so the model stays plain data for Supabase.
  final int accentValue;
  final int cylinderValue;
  final bool isLastOrdered;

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
        accentValue: json['accent_color'] as int? ?? 0xFFFF5A1F,
        cylinderValue: json['cylinder_color'] as int? ?? 0xFF1C6DD0,
        isLastOrdered: json['is_last_ordered'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brand': brand,
        'size_kg': sizeKg,
        'price_fcfa': priceFcfa,
        'accent_color': accentValue,
        'cylinder_color': cylinderValue,
        'is_last_ordered': isLastOrdered,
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
    id: 'sctm-12-5',
    brand: 'SCTM',
    sizeKg: 12.5,
    priceFcfa: 8000,
    accentValue: 0xFFB0202F,
    cylinderValue: 0xFFB0202F,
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
