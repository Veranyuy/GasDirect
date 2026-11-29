import 'package:flutter/material.dart';

import '../models/shop_item.dart';
import '../theme/app_theme.dart';

/// Product photo for a `shop_items` row.
///
/// The tile is a fixed square, so a slow or broken photo can never push the
/// card around: while the image loads, when it fails, and for every item with
/// no `image_url` yet, a category-coloured placeholder is drawn instead.
class ShopItemImage extends StatelessWidget {
  const ShopItemImage({
    super.key,
    required this.item,
    this.size = 44,
    this.radius = 11,
  });

  final ShopItem item;
  final double size;
  final double radius;

  static IconData iconFor(String category) => switch (category) {
        'kitchen' => Icons.soup_kitchen_outlined,
        'household' => Icons.home_outlined,
        'auto_part' => Icons.directions_car_outlined,
        'general' => Icons.inventory_2_outlined,
        'gas_accessory' => Icons.local_fire_department_outlined,
        _ => Icons.plumbing_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final url = item.imageUrl?.trim() ?? '';
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: url.isEmpty
            ? _fallback()
            : Image.network(
                url,
                key: ValueKey('shop-image-${item.id}'),
                width: size,
                height: size,
                // Decode at up to 3x the tile, so a 12 MP phone photo stays
                // crisp on high-density screens without holding the full
                // bitmap in memory.
                cacheWidth: (size * 3).round(),
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : _fallback(),
                errorBuilder: (_, _, _) => _fallback(),
              ),
      ),
    );
  }

  Widget _fallback() => Container(
        key: ValueKey('shop-image-fallback-${item.id}'),
        color: AppColors.flameSoft,
        alignment: Alignment.center,
        child: Icon(
          iconFor(item.category),
          size: size * 0.48,
          color: AppColors.flame,
        ),
      );
}
