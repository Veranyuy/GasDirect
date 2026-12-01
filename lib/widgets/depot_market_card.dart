import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/depot_listing.dart';
import '../models/distributor.dart';
import '../screens/distributor_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'market_ui.dart';

/// The depot's own photo at a fixed size, or a calm storefront tile while there
/// is none — and when a stored URL no longer loads.
class DepotPhotoTile extends StatelessWidget {
  const DepotPhotoTile({
    super.key,
    required this.depot,
    this.size = 68,
    this.radius = 12,
  });

  final Distributor depot;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      key: ValueKey('depot-photo-fallback-${depot.id}'),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: const Icon(
        Icons.storefront_rounded,
        size: 26,
        color: AppColors.inkFaint,
      ),
    );
    final url = depot.logoUrl?.trim() ?? '';
    if (url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        key: ValueKey('depot-photo-${depot.id}'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}

/// One approved depot in the Market tab: photo, city and distance badges, open
/// state, delivery fee and its cheapest refill — or the stock badge while it is
/// still setting up.
class DepotMarketCard extends StatelessWidget {
  const DepotMarketCard({
    super.key,
    required this.listing,
    required this.onOpen,
  });

  final DepotListing listing;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final depot = listing.depot;
    final km = state.distanceTo(listing);
    final price = listing.fromPriceFcfa;
    final fee = listing.deliveryFeeFcfa;

    return Container(
      key: ValueKey('market-depot-${depot.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: state.selectedDistributor?.id == depot.id
              ? AppColors.flame
              : AppColors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DepotPhotoTile(depot: depot),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            depot.businessName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.cardTitle.copyWith(fontSize: 13.5),
                          ),
                        ),
                        if (depot.ratingCount > 0) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: Color(0xFFE9A93B),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            strings.ratingLabel(depot.rating),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        MarketChip(
                          key: ValueKey('market-city-${depot.id}'),
                          label: strings.cityName(depot.city),
                          color: AppColors.ink,
                          background: AppColors.canvas,
                        ),
                        if (km != null)
                          MarketChip(
                            key: ValueKey('depot-distance-${depot.id}'),
                            label: strings.distanceLabel(km),
                            color: const Color(0xFF1C4E9A),
                            background: const Color(0xFFEAF2FF),
                          ),
                        DepotStatusChip(isOpen: depot.isOpen, strings: strings),
                        if (price == null)
                          MarketChip(
                            key: ValueKey('market-setting-up-${depot.id}'),
                            label: strings.settingUpStock,
                            color: const Color(0xFF8A5A00),
                            background: const Color(0xFFFFF4D6),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      depot.locationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  price == null
                      ? strings.settingUpStock
                      : strings.refillFrom(price),
                  key: ValueKey('depot-price-${depot.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: price == null ? AppColors.inkMuted : AppColors.flame,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // The city already has its own chip; without a published fee the
              // slot stays empty instead of repeating it.
              if (fee != null)
                Text(
                  strings.deliveryFeeLabel(fee),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(fontSize: 10.5),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: FilledButton(
              key: ValueKey('open-depot-${depot.id}'),
              onPressed: onOpen,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
                padding: EdgeInsets.zero,
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(strings.viewDepot),
            ),
          ),
        ],
      ),
    );
  }
}

/// A paid placement on Home: sponsor badge, tagline, distance and the depot's
/// cheapest refill, with one tap to its storefront.
class FeaturedDepotCard extends StatelessWidget {
  const FeaturedDepotCard({
    super.key,
    required this.listing,
    required this.onOpen,
  });

  final DepotListing listing;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final depot = listing.depot;
    final km = state.distanceTo(listing);
    final tagline = depot.featuredTagline;
    final price = listing.fromPriceFcfa;

    return Container(
      key: ValueKey('featured-depot-${depot.id}'),
      width: 250,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.flameSoft, width: 1.4),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DepotPhotoTile(depot: depot, size: 48, radius: 10),
              const SizedBox(width: 9),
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
                    Text(
                      tagline ?? strings.featuredPartner,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              MarketChip(
                key: ValueKey('featured-badge-${depot.id}'),
                label: strings.featuredBadge,
                color: AppColors.white,
                background: AppColors.flame,
              ),
              MarketChip(
                label: strings.cityName(depot.city),
                background: AppColors.canvas,
              ),
              if (km != null)
                MarketChip(
                  label: strings.distanceLabel(km),
                  color: const Color(0xFF1C4E9A),
                  background: const Color(0xFFEAF2FF),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            price == null ? strings.settingUpStock : strings.refillFrom(price),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: price == null ? AppColors.inkMuted : AppColors.flame,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: FilledButton(
              key: ValueKey('featured-depot-open-${depot.id}'),
              onPressed: onOpen,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink,
                padding: EdgeInsets.zero,
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(strings.viewDepot),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens [depot]'s storefront, asking first when the cart belongs to another
/// depot. Shared by Home, the Market tab and the order screens.
Future<void> openDepotStorefront(
  BuildContext context,
  Distributor depot,
) async {
  final state = GazScope.of(context);
  if (state.cartSwitchesDistributor) {
    final previous = state.selectedDistributor?.businessName ?? '';
    final proceed = await confirmDepotSwitch(
      context,
      from: previous,
      to: depot.businessName,
    );
    if (!proceed) return;
    await state.selectDistributor(depot, clearCart: true);
  } else {
    await state.selectDistributor(depot);
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DistributorScreen(distributor: depot),
    ),
  );
}
