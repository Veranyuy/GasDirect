import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../models/gas_product.dart';
import '../models/shop_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/gaz_top_bar.dart';
import '../widgets/market_ui.dart';
import '../widgets/shop_item_image.dart';
import 'checkout_screen.dart';
import 'shop_screen.dart';

/// One verified depot's storefront: its refills, extras and delivery zones.
///
/// Choosing a neighbourhood here sets the checkout zone and the delivery fee
/// the depot charges, and picking a cylinder opens the cash-on-delivery
/// checkout.
class DistributorScreen extends StatefulWidget {
  const DistributorScreen({super.key, required this.distributor});

  final Distributor distributor;

  @override
  State<DistributorScreen> createState() => _DistributorScreenState();
}

class _DistributorScreenState extends State<DistributorScreen> {
  bool _adopted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_adopted) return;
    _adopted = true;
    final state = GazScope.of(context);
    if (state.selectedDistributor?.id != widget.distributor.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) state.selectDistributor(widget.distributor);
      });
    }
  }

  Future<void> _order(GasProduct product) async {
    final state = GazScope.of(context);
    if (!widget.distributor.isOpen) {
      _toast(MarketStrings(state.language).depotClosedNotice);
      return;
    }
    state.selectProduct(product);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final depot = state.selectedDistributor ?? widget.distributor;
    final products = state.products;
    final zones = state.zones;
    final shopItems = state.shopItems;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: depot.businessName),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _DepotHeader(depot: depot, strings: strings),
                  if (!depot.isOpen) ...[
                    const SizedBox(height: 10),
                    _Notice(message: strings.depotClosedNotice),
                  ],
                  const SizedBox(height: 18),
                  MarketSectionTitle(title: strings.chooseNeighborhood),
                  Text(
                    strings.chooseNeighborhoodBody,
                    style: AppText.label.copyWith(fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  if (zones.isEmpty)
                    MarketCard(child: MarketEmpty(message: strings.noZonesYet))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final zone in zones)
                          ChoiceChip(
                            key: ValueKey('depot-zone-${zone.id}'),
                            label: Text(
                              '${zone.neighborhood} · ${fcfa(zone.feeFcfa)}',
                            ),
                            selected: state.selectedZone.id == zone.id,
                            onSelected: (_) => state.confirmLocation(
                              landmark: state.landmark,
                              latitude: zone.latitude,
                              longitude: zone.longitude,
                              zoneName: zone.name,
                            ),
                            selectedColor: AppColors.flameSoft,
                            backgroundColor: AppColors.white,
                            side: const BorderSide(color: AppColors.line),
                            labelStyle: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 20),
                  MarketSectionTitle(title: strings.depotRefills),
                  if (products.isEmpty)
                    MarketCard(child: MarketEmpty(message: strings.noDepotCatalogue))
                  else
                    for (final product in products)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _RefillRow(
                          product: product,
                          label: strings.orderRefill,
                          enabled: depot.isOpen,
                          onOrder: () => _order(product),
                        ),
                      ),
                  const SizedBox(height: 14),
                  MarketSectionTitle(title: strings.depotExtras),
                  if (shopItems.isEmpty)
                    MarketCard(
                      child: MarketEmpty(message: strings.noShopItems),
                    )
                  else
                    MarketCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          for (final item in shopItems)
                            _ExtraRow(item: item, enabled: depot.isOpen),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DepotHeader extends StatelessWidget {
  const _DepotHeader({required this.depot, required this.strings});

  final Distributor depot;
  final MarketStrings strings;

  @override
  Widget build(BuildContext context) {
    return MarketCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.flameSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  size: 22,
                  color: AppColors.flame,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      depot.businessName,
                      style: AppText.cardTitle.copyWith(fontSize: 15),
                    ),
                    Text(depot.locationLabel, style: AppText.label),
                  ],
                ),
              ),
              DepotStatusChip(isOpen: depot.isOpen, strings: strings),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              MarketChip(
                label: strings.verifiedBadge,
                color: const Color(0xFF0F6B39),
                background: const Color(0xFFE4F5EA),
              ),
              if (depot.ratingCount > 0)
                MarketChip(
                  label: '★ ${strings.ratingLabel(depot.rating)}',
                  color: AppColors.ink,
                  background: AppColors.canvas,
                ),
              for (final brand in depot.brandsCarried)
                MarketChip(label: brand, background: AppColors.canvas),
            ],
          ),
          if (depot.depotAddress.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.place_outlined,
                  size: 14,
                  color: AppColors.inkMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(depot.depotAddress, style: AppText.label),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF1D99B)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.schedule_rounded,
            size: 16,
            color: Color(0xFF8A5A00),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B4600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RefillRow extends StatelessWidget {
  const _RefillRow({
    required this.product,
    required this.label,
    required this.enabled,
    required this.onOrder,
  });

  final GasProduct product;
  final String label;
  final bool enabled;
  final VoidCallback onOrder;

  @override
  Widget build(BuildContext context) {
    return MarketCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 48,
            decoration: BoxDecoration(
              color: product.cylinder.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.propane_tank_rounded,
              size: 22,
              color: product.cylinder,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: AppText.cardTitle.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 2),
                Text(
                  '${fcfa(product.priceFcfa)} FCFA',
                  style: AppText.price.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 34,
            child: FilledButton(
              key: ValueKey('depot-order-${product.id}'),
              onPressed: enabled ? onOrder : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(label),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtraRow extends StatelessWidget {
  const _ExtraRow({required this.item, required this.enabled});

  final ShopItem item;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final quantity = state.quantityFor(item.id);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          ShopItemImage(item: item, size: 34, radius: 8),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.isFrench ? item.nameFr : item.nameEn,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  fcfa(item.priceFcfa),
                  style: AppText.label.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          if (quantity == 0)
            SizedBox(
              height: 30,
              child: OutlinedButton(
                onPressed: enabled && item.inStock
                    ? () => state.addShopItem(item)
                    : null,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(strings.addShopItemShort),
              ),
            )
          else
            ShopQtyStepper(
              quantity: quantity,
              itemId: item.id,
              keyPrefix: 'depot-shop',
              onAdd: enabled && item.inStock
                  ? () => state.addShopItem(item)
                  : null,
              onRemove: () => state.removeShopItem(item),
            ),
        ],
      ),
    );
  }
}
