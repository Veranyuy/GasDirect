import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/gaz_strings.dart';
import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../models/shop_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'market_ui.dart';
import 'shop_item_image.dart';

/// Opens the customer's enlarged view of one shop item's photos.
Future<void> showShopItemPhotoSheet(BuildContext context, ShopItem item) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ShopItemPhotoSheet(item: item),
  );
}

/// One item's product detail sheet: the photos at sheet size (hero first, then
/// every other angle) above the price and shelf, the depot selling it with its
/// open/closed state, the description and specifications built from the fields
/// `ShopItem` really carries, and an add-to-cart button that stops at the
/// stock. Items without a photo open too, drawing the same category tile the
/// 34–44px thumbnail shows.
class ShopItemPhotoSheet extends StatefulWidget {
  const ShopItemPhotoSheet({super.key, required this.item});

  final ShopItem item;

  @override
  State<ShopItemPhotoSheet> createState() => _ShopItemPhotoSheetState();
}

class _ShopItemPhotoSheetState extends State<ShopItemPhotoSheet> {
  final PageController _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Thumbnails jump instead of animating, so a supplier comparing angles never
  /// waits on a slide, and the page controller stays the single source of the
  /// current photo.
  void _show(int page) {
    if (!_pages.hasClients) return;
    _pages.jumpToPage(page);
    setState(() => _index = page);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final state = GazScope.of(context);
    final t = state.t;
    final screen = MediaQuery.sizeOf(context);
    // Square, as large as the phone allows, so the full photo is readable
    // without leaving the sheet.
    final side = math.min(
      math.min(screen.width - 48, screen.height * 0.55),
      420.0,
    );
    final photos = item.photoUrls;

    // The item's own depot, not whichever city happens to be browsed. A row
    // saved before the marketplace carries no depot id and falls back to the
    // depot the storefront is showing.
    Distributor? depot;
    for (final row in state.distributors) {
      if (row.id == item.distributorId) depot = row;
    }
    if (depot == null && item.distributorId.isEmpty) {
      depot = state.selectedDistributor;
    }
    final inCart = state.quantityFor(item.id);
    // One more only while the shelf still covers what the cart already holds.
    final canAdd = item.inStock && inCart < item.stockQty;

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
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (photos.isEmpty)
                              _fallback(side)
                            else
                              PageView.builder(
                                key: ValueKey('shop-photo-gallery-${item.id}'),
                                controller: _pages,
                                itemCount: photos.length,
                                onPageChanged: (page) =>
                                    setState(() => _index = page),
                                itemBuilder: (context, page) =>
                                    _photo(photos[page], page, side),
                              ),
                            if (photos.length > 1)
                              Positioned(
                                right: 10,
                                bottom: 10,
                                child: Container(
                                  key: ValueKey('shop-photo-counter-${item.id}'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.ink.withValues(alpha: 0.62),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${_index + 1} / ${photos.length}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (photos.length > 1) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 52,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: photos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, page) => _thumbnail(
                          photos[page],
                          page,
                        ),
                      ),
                    ),
                  ],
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
                  if (depot != null) ...[
                    const SizedBox(height: 14),
                    _depotCard(depot, MarketStrings(state.language)),
                  ],
                  const SizedBox(height: 18),
                  _sectionTitle(t.shopAboutItem),
                  const SizedBox(height: 6),
                  Text(
                    t.shopItemSummary(
                      name: t.shopItemName(item),
                      category: t.shopCategory(item.category),
                      depot: depot?.businessName ?? t.shopSomeDepot,
                      price: fcfa(item.priceFcfa),
                      stock: item.inStock
                          ? t.shopInStock(item.stockQty)
                          : t.shopOutOfStock.toLowerCase(),
                    ),
                    key: ValueKey('shop-detail-description-${item.id}'),
                    style: AppText.label.copyWith(fontSize: 12.5, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  _sectionTitle(t.shopSpecs),
                  const SizedBox(height: 8),
                  _specs(item, t, depot, photos.length),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      key: ValueKey('shop-detail-add-${item.id}'),
                      onPressed: canAdd ? () => state.addShopItem(item) : null,
                      child: Text(
                        item.inStock ? t.shopAddToCart : t.shopOutOfStock,
                      ),
                    ),
                  ),
                  if (inCart > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      t.shopInYourCart(inCart),
                      key: ValueKey('shop-detail-cart-${item.id}'),
                      textAlign: TextAlign.center,
                      style: AppText.label,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One full-size angle. The first keeps the key the single-photo sheet had.
  Widget _photo(String url, int page, double side) => Image.network(
        url,
        key: ValueKey(
          page == 0
              ? 'shop-photo-large-${widget.item.id}'
              : 'shop-photo-large-${widget.item.id}-$page',
        ),
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _fallback(side),
        errorBuilder: (_, _, _) => _fallback(side),
      );

  /// Strip of every angle, the open one outlined; tapping shows it above.
  Widget _thumbnail(String url, int page) {
    final selected = page == _index;
    return GestureDetector(
      key: ValueKey('shop-photo-thumb-${widget.item.id}-$page'),
      onTap: () => _show(page),
      child: Container(
        width: 52,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.flame : AppColors.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallback(52),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) =>
      Text(title, style: AppText.sectionTitle.copyWith(fontSize: 14));

  /// Who stocks it and whether that depot is taking orders right now, so a
  /// customer knows the part is a short ride away — or that the depot is shut.
  Widget _depotCard(Distributor depot, MarketStrings strings) => Container(
        key: ValueKey('shop-detail-depot-${widget.item.id}'),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.flameSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.storefront_outlined,
                size: 18,
                color: AppColors.flame,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    depot.businessName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    depot.locationLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            DepotStatusChip(isOpen: depot.isOpen, strings: strings),
          ],
        ),
      );

  /// The facts read straight off [ShopItem] — no invented spec rows.
  Widget _specs(
    ShopItem item,
    GazStrings t,
    Distributor? depot,
    int photoCount,
  ) {
    final rows = <(String, String)>[
      (t.shopSpecCategory, t.shopCategory(item.category)),
      (
        t.shopSpecStock,
        item.inStock ? t.shopInStock(item.stockQty) : t.shopOutOfStock,
      ),
      (
        t.shopSpecAvailability,
        item.isAvailable ? t.shopAvailable : t.shopUnavailable,
      ),
      (t.shopSpecPhotos, t.shopPhotoCount(photoCount)),
      if (depot != null) ...[
        (t.shopSpecDepot, depot.businessName),
        (t.shopSpecCity, depot.locationLabel),
      ],
    ];

    return Container(
      key: ValueKey('shop-detail-specs-${item.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 116,
                    child: Text(rows[i].$1, style: AppText.label),
                  ),
                  Expanded(
                    child: Text(
                      rows[i].$2,
                      style: AppText.label.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The same category tile the thumbnail draws when there is no photo, at
  /// sheet scale.
  Widget _fallback(double side) => Container(
        key: ValueKey('shop-photo-large-fallback-${widget.item.id}'),
        color: AppColors.flameSoft,
        alignment: Alignment.center,
        child: Icon(
          ShopItemImage.iconFor(widget.item.category),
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
