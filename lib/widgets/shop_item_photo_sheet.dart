import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/shop_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'shop_item_image.dart';

/// Opens the customer's enlarged view of one shop item photo.
Future<void> showShopItemPhotoSheet(BuildContext context, ShopItem item) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ShopItemPhotoSheet(item: item),
  );
}

/// The depot's product photo at sheet size, with the item's name, price and
/// stock. Items without an `image_url` open too, drawing the same category
/// tile the 34–44px thumbnail shows.
class ShopItemPhotoSheet extends StatelessWidget {
  const ShopItemPhotoSheet({super.key, required this.item});

  final ShopItem item;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    final screen = MediaQuery.sizeOf(context);
    // Square, as large as the phone allows, so the full photo is readable
    // without leaving the sheet.
    final side = math.min(
      math.min(screen.width - 48, screen.height * 0.55),
      420.0,
    );
    final url = item.imageUrl?.trim() ?? '';

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: screen.height * 0.92,
        ),
        child: Container(
          key: const ValueKey('shop-photo-sheet'),
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          t.shopItemName(item),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sectionTitle,
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('shop-photo-sheet-close'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: AppColors.inkMuted,
                        tooltip:
                            MaterialLocalizations.of(context).closeButtonTooltip,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: SizedBox(
                      width: double.infinity,
                      height: side,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: url.isEmpty
                            ? _fallback(side)
                            : Image.network(
                                url,
                                key: ValueKey('shop-photo-large-${item.id}'),
                                fit: BoxFit.cover,
                                loadingBuilder: (context, child, progress) =>
                                    progress == null
                                        ? child
                                        : _fallback(side),
                                errorBuilder: (_, _, _) => _fallback(side),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          fcfa(item.priceFcfa),
                          style: AppText.price,
                        ),
                      ),
                      Text(
                        item.inStock
                            ? t.shopInStock(item.stockQty)
                            : t.shopOutOfStock,
                        style: AppText.label.copyWith(
                          color: item.inStock
                              ? AppColors.inkMuted
                              : const Color(0xFFB42318),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The same category tile the thumbnail draws when there is no photo, at
  /// sheet scale.
  Widget _fallback(double side) => Container(
        key: ValueKey('shop-photo-large-fallback-${item.id}'),
        color: AppColors.flameSoft,
        alignment: Alignment.center,
        child: Icon(
          ShopItemImage.iconFor(item.category),
          size: side * 0.28,
          color: AppColors.flame,
        ),
      );
}

/// Tappable thumbnail that opens [ShopItemPhotoSheet] for this item.
class ShopItemPhotoButton extends StatelessWidget {
  const ShopItemPhotoButton({
    super.key,
    required this.item,
    required this.size,
    this.radius = 11,
  });

  final ShopItem item;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Tooltip(
      message: t.shopViewPhoto,
      child: GestureDetector(
        key: ValueKey('shop-photo-open-${item.id}'),
        onTap: () => showShopItemPhotoSheet(context, item),
        child: ShopItemImage(item: item, size: size, radius: radius),
      ),
    );
  }
}
