import 'package:flutter/material.dart';

import '../models/shop_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/gaz_top_bar.dart';
import 'checkout_screen.dart';

/// Gas parts and household extras, grouped by category, with a cart that can
/// ride along with a cylinder refill or be ordered on its own.
class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key});

  static const List<String> categories = ['accessories', 'kitchen', 'household'];

  void _checkout(BuildContext context, {required bool accessoriesOnly}) {
    final state = GazScope.of(context);
    state.setAccessoriesOnly(accessoriesOnly);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: t.shopTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                children: [
                  Text(t.shopSubtitle, style: AppText.label),
                  const SizedBox(height: 14),
                  for (final category in categories) ...[
                    if (state.shopItems.any(
                      (item) => item.category == category,
                    )) ...[
                      Text(
                        t.shopCategory(category),
                        style: AppText.sectionTitle,
                      ),
                      const SizedBox(height: 8),
                      for (final item in state.shopItems.where(
                        (item) => item.category == category,
                      ))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ShopItemTile(item: item),
                        ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ],
              ),
            ),
            _ShopCartBar(
              count: state.cartCount,
              total: state.cartTotalFcfa,
              onAddToGas: () => _checkout(context, accessoriesOnly: false),
              onExtrasOnly: () => _checkout(context, accessoriesOnly: true),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShopItemTile extends StatelessWidget {
  const _ShopItemTile({required this.item});

  final ShopItem item;

  IconData get _icon => switch (item.category) {
        'kitchen' => Icons.soup_kitchen_outlined,
        'household' => Icons.home_outlined,
        _ => Icons.plumbing_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final quantity = state.quantityFor(item.id);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.flameSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(_icon, size: 19, color: AppColors.flame),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.shopItemName(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  item.inStock
                      ? '${fcfa(item.priceFcfa)} · ${t.shopInStock(item.stockQty)}'
                      : t.shopOutOfStock,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(
                    color: item.inStock
                        ? AppColors.inkMuted
                        : const Color(0xFFB42318),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (quantity == 0)
            SizedBox(
              height: 34,
              child: FilledButton(
                key: ValueKey('shop-add-${item.id}'),
                onPressed: item.inStock
                    ? () => state.addShopItem(item)
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(62, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(t.shopAdd),
              ),
            )
          else
            ShopQtyStepper(
              quantity: quantity,
              keyPrefix: 'shop',
              itemId: item.id,
              onAdd: item.inStock ? () => state.addShopItem(item) : null,
              onRemove: () => state.removeShopItem(item),
            ),
        ],
      ),
    );
  }
}

/// − qty + control shared by the shop list and the home shelf.
class ShopQtyStepper extends StatelessWidget {
  const ShopQtyStepper({
    super.key,
    required this.quantity,
    required this.itemId,
    required this.keyPrefix,
    required this.onAdd,
    required this.onRemove,
  });

  final int quantity;
  final String itemId;
  final String keyPrefix;
  final VoidCallback? onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          key: ValueKey('$keyPrefix-minus-$itemId'),
          icon: Icons.remove_rounded,
          tooltip: t.shopRemoveOne,
          onTap: onRemove,
        ),
        SizedBox(
          width: 26,
          child: Text(
            '$quantity',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
        _StepButton(
          key: ValueKey('$keyPrefix-plus-$itemId'),
          icon: Icons.add_rounded,
          tooltip: t.shopAddOne,
          onTap: onAdd,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Icon(
              icon,
              size: 17,
              color: onTap == null ? AppColors.inkFaint : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _ShopCartBar extends StatelessWidget {
  const _ShopCartBar({
    required this.count,
    required this.total,
    required this.onAddToGas,
    required this.onExtrasOnly,
  });

  final int count;
  final int total;
  final VoidCallback onAddToGas;
  final VoidCallback onExtrasOnly;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: SafeArea(
        top: false,
        child: count == 0
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  t.shopCartEmpty,
                  textAlign: TextAlign.center,
                  style: AppText.label,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${t.extrasLabel} · $count',
                          style: AppText.cardTitle,
                        ),
                      ),
                      Text(fcfa(total), style: AppText.price),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      key: const ValueKey('shop-checkout-gas'),
                      onPressed: onAddToGas,
                      child: Text(
                        t.shopAddToGas,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: TextButton(
                      key: const ValueKey('shop-checkout-only'),
                      onPressed: onExtrasOnly,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.ink,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(
                        t.shopOrderOnly,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
