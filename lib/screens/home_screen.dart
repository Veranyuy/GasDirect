import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/depot_listing.dart';
import '../models/gas_product.dart';
import '../models/order.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/city_selector.dart';
import '../widgets/cylinder_art.dart';
import '../widgets/depot_market_card.dart';
import '../widgets/estimate_disclaimer.dart';
import '../widgets/market_ui.dart';
import '../widgets/gas_depletion_card.dart';
import '../widgets/language_toggle.dart';
import '../widgets/map_backdrop.dart';
import '../widgets/shop_item_photo_sheet.dart';
import 'checkout_screen.dart';
import '../models/shop_item.dart';
import 'admin_sign_in_screen.dart';
import 'dispatch_screen.dart';
import 'shop_screen.dart';
import 'smart_pin_screen.dart';
import 'tracking_screen.dart';
import 'usage_survey_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _landmarkController = TextEditingController();
  final FocusNode _landmarkFocus = FocusNode();
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = GazScope.of(context);
    if (!identical(_state, state)) {
      _state?.removeListener(_syncLandmark);
      _state = state;
      _landmarkController.text = state.landmark;
      state.addListener(_syncLandmark);
    }
  }

  void _syncLandmark() {
    final landmark = _state?.landmark;
    if (landmark == null || _landmarkFocus.hasFocus) return;
    if (_landmarkController.text != landmark) {
      _landmarkController.text = landmark;
    }
  }

  @override
  void dispose() {
    _state?.removeListener(_syncLandmark);
    _landmarkController.dispose();
    _landmarkFocus.dispose();
    super.dispose();
  }

  Future<void> _openCheckout(GasProduct product) async {
    final state = GazScope.of(context);
    state.selectProduct(product);
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const CheckoutScreen()));
  }

  Future<void> _openSmartPin() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SmartPinScreen()));
  }

  Future<void> _openUsageSurvey() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const UsageSurveyScreen()));
  }

  Future<void> _openShop() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ShopScreen()));
  }

  void _quickReorder() {
    final state = GazScope.of(context)..reorderLast();
    _openCheckout(state.selectedProduct);
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final depletion = state.gasDepletion;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 22),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _HomeHeader(
              isAdmin: state.isAdmin,
              onOpenAdmin: () => openAdminPanel(context),
              onOpsLongPress: () => openDispatchConsole(context),
            ),
          ),
          if (state.isOffline && state.products.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _OfflineBanner(busy: state.isLoading, onRetry: state.load),
            ),
          ],
          if (state.activeOrder != null) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _ActiveOrderBanner(order: state.activeOrder!),
            ),
          ],
          const SizedBox(height: 16),
          const _HomeDepots(),
          const SizedBox(height: 18),
          if (state.products.isEmpty) ...[
            // A failed fetch is a connection problem; a depot that has not
            // published prices is not, and gets its own message.
            if (state.isLoading || state.isOffline)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _CatalogueUnavailable(
                  busy: state.isLoading,
                  onRetry: state.load,
                ),
              )
            else if (state.distributors.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: _CatalogueEmpty(),
              ),
            // A city with no depot at all is already explained by the shelf
            // above, so it adds no second empty card here.
            if (state.isLoading ||
                state.isOffline ||
                state.distributors.isNotEmpty)
              const SizedBox(height: 22),
          ] else ...[
            // Only opted-in customers get a card here. A skipped survey leaves
            // no top slot at all, so the cylinders lead the page.
            if (depletion != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GasDepletionCard(
                  depletion: depletion,
                  onRecalibrate: _openUsageSurvey,
                  onRefill: _quickReorder,
                  onShowEstimateInfo: () =>
                      EstimateDisclaimerSheet.show(context),
                ),
              ),
              const SizedBox(height: 22),
            ],
            _CylinderCarousel(
              products: state.products,
              selectedId: state.selectedProduct.id,
              onSwap: _openCheckout,
            ),
            const SizedBox(height: 22),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(state.t.quickActions, style: AppText.sectionTitle),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _QuickActionsCard(
              zoneName: state.zoneName.isEmpty
                  ? state.t.noDeliveryZone
                  : state.zoneName,
              controller: _landmarkController,
              focusNode: _landmarkFocus,
              onOpenMap: _openSmartPin,
              onChanged: state.updateLandmark,
            ),
          ),
          const SizedBox(height: 22),
          _ShopShelf(
            items: state.shopItems.take(5).toList(),
            onSeeAll: _openShop,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Paid placements on Home, plus the closest depot elsewhere when the selected
/// city has none, an explanation while the platform is empty, and the way into
/// the full Market.
class _HomeDepots extends StatelessWidget {
  const _HomeDepots();

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final featured = state.featuredListings;
    final nearest = state.nearestAvailableDepot;
    final showNearest =
        state.shouldSurfaceNearestElsewhere &&
        nearest != null &&
        !featured.any((listing) => listing.depot.id == nearest.depot.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (featured.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MarketSectionTitle(title: strings.featuredTitle),
          ),
          SizedBox(
            height: 248,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              itemCount: featured.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) => FeaturedDepotCard(
                listing: featured[index],
                onOpen: () =>
                    openDepotStorefront(context, featured[index].depot),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (showNearest)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _NearestDepotCard(listing: nearest),
          ),
        // A bare CTA would leave the page saying nothing about why it is empty.
        if (!state.marketLoading && state.approvedDepotCount == 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MarketCard(
              child: MarketEmpty(
                icon: Icons.storefront_outlined,
                message: state.marketLoaded
                    ? strings.noDepotsAtAll
                    : strings.marketUnavailable,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: SizedBox(
            height: 48,
            child: FilledButton(
              key: const ValueKey('browse-market-cta'),
              onPressed: state.browseDepotsNow,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.storefront_rounded, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      strings.browseAllDepots,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The closest approved depot anywhere, named with its city and distance so it
/// never reads as a local depot.
class _NearestDepotCard extends StatelessWidget {
  const _NearestDepotCard({required this.listing});

  final DepotListing listing;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final depot = listing.depot;
    final km = state.distanceTo(listing);

    return MarketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.nearestAvailableDepot,
            key: const ValueKey('home-nearest-label'),
            style: AppText.cardTitle.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 3),
          Text(
            km == null
                ? strings.cityName(depot.city)
                : strings.awayIn(
                    strings.distanceLabel(km),
                    strings.cityName(depot.city),
                  ),
            style: AppText.label.copyWith(fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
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
                      depot.locationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 32,
                child: FilledButton(
                  key: ValueKey('nearest-depot-open-${depot.id}'),
                  onPressed: () => openDepotStorefront(context, depot),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.flame,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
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
        ],
      ),
    );
  }
}

/// The delivery in progress, one tap from its live tracking screen.
class _ActiveOrderBanner extends StatelessWidget {
  const _ActiveOrderBanner({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final strings = MarketStrings(GazScope.of(context).language);

    return Material(
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const ValueKey('home-active-order'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => TrackingScreen(order: order)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              const Icon(
                Icons.local_shipping_rounded,
                size: 18,
                color: AppColors.white,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.trackYourDelivery,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.white,
                      ),
                    ),
                    Text(
                      '${order.code} · ${order.landmark}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xB3FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Visible, localised warning when the last fetch failed or timed out.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.busy, required this.onRetry});

  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF1D99B)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 16,
            color: Color(0xFF8A5A00),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t.offlineBanner,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B4600),
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: busy ? null : onRetry,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF6B4600),
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: Text(t.retry),
          ),
        ],
      ),
    );
  }
}

/// Fresh install with no server and no cached snapshot: never show fake gas.
class _CatalogueUnavailable extends StatelessWidget {
  const _CatalogueUnavailable({required this.busy, required this.onRetry});

  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          if (busy)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.6),
            )
          else
            const Icon(
              Icons.cloud_off_rounded,
              size: 30,
              color: AppColors.inkMuted,
            ),
          const SizedBox(height: 12),
          Text(
            busy ? t.loadingCatalogue : t.catalogueUnavailableTitle,
            textAlign: TextAlign.center,
            style: AppText.cardTitle,
          ),
          if (!busy) ...[
            const SizedBox(height: 6),
            Text(
              t.catalogueUnavailableBody,
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(height: 1.4),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(onPressed: onRetry, child: Text(t.retry)),
            ),
          ],
        ],
      ),
    );
  }
}

/// An approved depot that has not published cylinder prices yet.
class _CatalogueEmpty extends StatelessWidget {
  const _CatalogueEmpty();

  @override
  Widget build(BuildContext context) {
    final t = GazScope.of(context).t;
    return Container(
      key: const ValueKey('catalogue-empty'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 30,
            color: AppColors.inkMuted,
          ),
          const SizedBox(height: 12),
          Text(
            t.catalogueEmptyTitle,
            textAlign: TextAlign.center,
            style: AppText.cardTitle,
          ),
          const SizedBox(height: 6),
          Text(
            t.catalogueEmptyBody,
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.isAdmin,
    required this.onOpenAdmin,
    required this.onOpsLongPress,
  });

  /// Only an authenticated admin ever sees the shield button.
  final bool isAdmin;
  final VoidCallback onOpenAdmin;

  /// The rider console keeps its own hidden entry on the subtitle.
  final VoidCallback onOpsLongPress;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;

    return Row(
      children: [
        GestureDetector(
          key: const ValueKey('gazdirect-logo'),
          behavior: HitTestBehavior.opaque,
          onLongPress: onOpenAdmin,
          child: Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.flame,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_fire_department_rounded,
              color: AppColors.white,
              size: 22,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.brand,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.4,
                ),
              ),
              // The city pill drives the marketplace; a long press keeps the
              // hidden ops console entry the old subtitle carried.
              CitySelector(
                key: const ValueKey('gazdirect-service-cities'),
                onLongPress: onOpsLongPress,
              ),
            ],
          ),
        ),
        if (isAdmin)
          IconButton(
            key: const ValueKey('admin-header-entry'),
            onPressed: onOpenAdmin,
            tooltip: 'Admin Panel',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            icon: const Icon(
              Icons.shield_outlined,
              size: 20,
              color: AppColors.ink,
            ),
          ),
        LanguageToggle(language: state.language, onChanged: state.setLanguage),
      ],
    );
  }
}

class _CylinderCarousel extends StatelessWidget {
  const _CylinderCarousel({
    required this.products,
    required this.selectedId,
    required this.onSwap,
  });

  final List<GasProduct> products;
  final String selectedId;
  final ValueChanged<GasProduct> onSwap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 218,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final product = products[index];
          return _CylinderCard(
            product: product,
            selected: product.id == selectedId,
            onSwap: () => onSwap(product),
          );
        },
      ),
    );
  }
}

class _CylinderCard extends StatelessWidget {
  const _CylinderCard({
    required this.product,
    required this.selected,
    required this.onSwap,
  });

  final GasProduct product;
  final bool selected;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 154,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? AppColors.flame : AppColors.line,
          width: selected ? 1.6 : 1,
        ),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            product.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.cardTitle.copyWith(fontSize: 12.5),
          ),
          Expanded(
            child: Center(child: CylinderArt(product: product, height: 82)),
          ),
          Text(
            product.brand,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: thousands(product.priceFcfa),
                  style: AppText.price.copyWith(fontSize: 15),
                ),
                const TextSpan(
                  text: ' FCFA',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 34,
            child: FilledButton(
              onPressed: onSwap,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.flame,
                minimumSize: const Size(0, 34),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(
                GazScope.of(context).t.swapRefill,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shop teaser on Home: tap a card to bundle extras with the next refill.
class _ShopShelf extends StatelessWidget {
  const _ShopShelf({required this.items, required this.onSeeAll});

  final List<ShopItem> items;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(child: Text(t.shopTitle, style: AppText.sectionTitle)),
              SizedBox(
                height: 36,
                child: TextButton(
                  onPressed: onSeeAll,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.flame,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(t.shopSeeAll),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 152,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) => _ShopShelfCard(item: items[index]),
          ),
        ),
      ],
    );
  }
}

class _ShopShelfCard extends StatelessWidget {
  const _ShopShelfCard({required this.item});

  final ShopItem item;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    final quantity = state.quantityFor(item.id);

    return Container(
      width: 158,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: quantity > 0 ? AppColors.flame : AppColors.line,
        ),
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShopItemPhotoButton(item: item, size: 38, radius: 9),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.shopItemName(item),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.cardTitle.copyWith(
                      fontSize: 12.5,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            fcfa(item.priceFcfa),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.price.copyWith(fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 32,
            child: quantity == 0
                ? SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: ValueKey('home-shop-add-${item.id}'),
                      onPressed: item.inStock
                          ? () => state.addShopItem(item)
                          : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(t.shopAdd),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: ShopQtyStepper(
                      quantity: quantity,
                      itemId: item.id,
                      keyPrefix: 'home-shop',
                      onAdd: item.inStock
                          ? () => state.addShopItem(item)
                          : null,
                      onRemove: () => state.removeShopItem(item),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionsCard extends StatelessWidget {
  const _QuickActionsCard({
    required this.zoneName,
    required this.controller,
    required this.focusNode,
    required this.onOpenMap,
    required this.onChanged,
  });

  final String zoneName;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onOpenMap;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: softShadow,
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: onOpenMap,
            behavior: HitTestBehavior.opaque,
            child: SizedBox(
              height: 104,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const MapBackdrop(showLabels: false, showRoute: false),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: floatingShadow,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            size: 15,
                            color: AppColors.ink,
                          ),
                          const SizedBox(width: 6),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                GazScope.of(context).t.currentLocation,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.inkMuted,
                                ),
                              ),
                              Text(
                                zoneName,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 17,
                            color: AppColors.inkMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                hintText: GazScope.of(context).t.landmarkHint,
                hintStyle: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkFaint,
                ),
                isDense: true,
                filled: true,
                fillColor: AppColors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 15,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppColors.flame,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
