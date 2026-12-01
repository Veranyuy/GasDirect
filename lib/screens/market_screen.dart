import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/depot_listing.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/city_selector.dart';
import '../widgets/depot_market_card.dart';
import '../widgets/market_ui.dart';

/// Every verified depot on the platform, nearest first, with a search box and
/// brand chips. Unlike Home it is not limited to the selected city: a customer
/// whose town has no depot yet still sees the closest ones elsewhere.
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String? _brand;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(DepotListing listing) {
    final depot = listing.depot;
    final brand = _brand;
    if (brand != null &&
        !depot.brandsCarried.any(
          (carried) => carried.toLowerCase() == brand.toLowerCase(),
        )) {
      return false;
    }
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    return depot.businessName.toLowerCase().contains(query) ||
        depot.city.toLowerCase().contains(query) ||
        depot.neighborhood.toLowerCase().contains(query) ||
        depot.brandsCarried.any(
          (carried) => carried.toLowerCase().contains(query),
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final listings = state.marketListings;
    // "Nearest first" is only true when a depot could actually be measured.
    final hasDistance = listings.any(
      (listing) => state.distanceTo(listing) != null,
    );
    final brands = <String>{
      for (final listing in listings) ...listing.depot.brandsCarried,
    }.toList()..sort();
    final filtered = [
      for (final listing in listings)
        if (_matches(listing)) listing,
    ];
    final nearest = listings.isEmpty || state.hasLocalDepots
        ? null
        : listings.first;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  strings.marketTitle,
                  style: AppText.sectionTitle.copyWith(fontSize: 20),
                ),
              ),
              const CitySelector(),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            strings.marketIntro,
            style: AppText.label.copyWith(fontSize: 11, height: 1.3),
          ),
          if (nearest != null) ...[
            const SizedBox(height: 10),
            _NearestNotice(listing: nearest, city: state.city),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('market-search'),
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13, color: AppColors.ink),
            decoration: InputDecoration(
              hintText: strings.searchDepots,
              hintStyle: const TextStyle(
                fontSize: 12.5,
                color: AppColors.inkFaint,
              ),
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              filled: true,
              fillColor: AppColors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 14,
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
          if (brands.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: brands.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final brand = index == 0 ? null : brands[index - 1];
                  final selected = _brand == brand;
                  return ChoiceChip(
                    key: ValueKey('market-brand-${brand ?? 'all'}'),
                    label: Text(brand ?? strings.allBrands),
                    selected: selected,
                    onSelected: (_) => setState(() => _brand = brand),
                    backgroundColor: AppColors.white,
                    selectedColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.line),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? AppColors.white : AppColors.ink,
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  strings.allDepots,
                  style: AppText.sectionTitle.copyWith(fontSize: 15),
                ),
              ),
              if (hasDistance)
                MarketChip(
                  key: const ValueKey('depot-nearest-first'),
                  label: strings.nearestFirst,
                  color: const Color(0xFF1C4E9A),
                  background: const Color(0xFFEAF2FF),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (state.marketLoading)
            const MarketLoading()
          else if (filtered.isEmpty)
            MarketCard(
              child: MarketEmpty(
                icon: Icons.storefront_outlined,
                message: !state.marketLoaded
                    ? strings.marketUnavailable
                    : listings.isEmpty
                    ? strings.noDepotsAtAll
                    : strings.noSearchResults,
                action: state.marketLoaded
                    ? null
                    : TextButton(
                        key: const ValueKey('market-retry'),
                        onPressed: state.loadMarketplace,
                        child: Text(strings.retry),
                      ),
              ),
            )
          else
            for (final listing in filtered)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DepotMarketCard(
                  listing: listing,
                  onOpen: () => openDepotStorefront(context, listing.depot),
                ),
              ),
        ],
      ),
    );
  }
}

/// Says where the closest depot is when the selected city has none, so the list
/// below never reads as a dead end.
class _NearestNotice extends StatelessWidget {
  const _NearestNotice({required this.listing, required this.city});

  final DepotListing listing;
  final String city;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final km = state.distanceTo(listing);
    final message = km == null
        ? strings.noDepotHereYet(city)
        : strings.nearestAvailableLine(
            strings.distanceLabel(km),
            listing.depot.city,
          );

    return Container(
      key: const ValueKey('market-nearest-notice'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFC5D8F7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.near_me_rounded, size: 16, color: Color(0xFF1C4E9A)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: Color(0xFF173B75),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
