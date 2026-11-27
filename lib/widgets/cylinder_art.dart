import 'package:flutter/material.dart';

import '../config/brand_images.dart';
import '../models/gas_product.dart';
import 'gas_cylinder.dart';

/// The cylinder shown on a brand card: the bundled product photo when the
/// brand has one, otherwise the drawn [GasCylinder].
///
/// Both branches occupy the same box, so the card does not shift while an image
/// decodes, and a missing or unreadable file degrades to the vector cylinder
/// instead of a broken-image icon.
class CylinderArt extends StatelessWidget {
  const CylinderArt({super.key, required this.product, this.height = 84});

  final GasProduct product;
  final double height;

  @override
  Widget build(BuildContext context) {
    final asset = BrandImages.assetFor(product.brand);

    // Cap the art at [height] but never distort it when the card is shorter:
    // AspectRatio keeps the cylinder footprint while the card text decides how
    // much room is left.
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height),
      child: AspectRatio(
        aspectRatio: GasCylinder.aspectRatio,
        child: asset == null
            ? GasCylinder(color: product.cylinder, height: height)
            : Image.asset(
                asset,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stackTrace) => GasCylinder(
                  color: product.cylinder,
                  height: height,
                ),
              ),
      ),
    );
  }
}
