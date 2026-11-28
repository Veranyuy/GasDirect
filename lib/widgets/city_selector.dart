import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// The city pill on the Home header. Tapping it opens the nationwide picker;
/// long-pressing keeps the hidden ops console entry the subtitle used to have.
class CitySelector extends StatelessWidget {
  const CitySelector({super.key, this.onLongPress});

  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);

    return GestureDetector(
      key: const ValueKey('home-city-selector'),
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openCityPicker(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 13,
                  color: AppColors.flame,
                ),
                const SizedBox(width: 3),
                Text(
                  strings.cityName(state.city),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 15,
                  color: AppColors.inkMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Searchable city sheet. Lists the shortlisted Cameroonian cities and lets the
/// shopper type any other town, so a depot outside the shortlist is reachable.
/// Returns the chosen city, or null when the sheet is dismissed.
Future<String?> showCityPicker(BuildContext context) async {
  final state = GazScope.of(context);
  final strings = MarketStrings(state.language);

  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => _CityPickerSheet(
      selected: state.city,
      strings: strings,
    ),
  );
}

class _CityPickerSheet extends StatefulWidget {
  const _CityPickerSheet({required this.selected, required this.strings});

  final String selected;
  final MarketStrings strings;

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> get _matches {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return kCameroonCities;
    return [
      for (final city in kCameroonCities)
        if (city.toLowerCase().contains(query)) city,
    ];
  }

  /// The typed town, offered only when it is not already one of the matches.
  String? get _custom {
    final typed = normalizeCity(_query);
    if (typed.length < 2) return null;
    final known = _matches.any(
      (city) => city.toLowerCase() == typed.toLowerCase(),
    );
    return known ? null : typed;
  }

  void _pick(String city) => Navigator.of(context).pop(city);

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final matches = _matches;
    final custom = _custom;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(strings.chooseCity, style: AppText.sectionTitle),
              const SizedBox(height: 2),
              Text(strings.chooseCityBody, style: AppText.label),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('city-search'),
                controller: _search,
                textCapitalization: TextCapitalization.words,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: strings.searchCity,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 300,
                child: ListView(
                  children: [
                    for (final city in matches)
                      _CityOption(
                        city: city,
                        label: strings.cityName(city),
                        selected: city == widget.selected,
                        onTap: () => _pick(city),
                      ),
                    if (custom != null)
                      _CityOption(
                        city: 'custom',
                        label: strings.useCustomCity(custom),
                        selected: custom == widget.selected,
                        onTap: () => _pick(custom),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CityOption extends StatelessWidget {
  const _CityOption({
    required this.city,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String city;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.flameSoft : AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('city-option-$city'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 18,
                  color: selected ? AppColors.flame : AppColors.inkFaint,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the picker and applies the choice to the marketplace.
Future<void> openCityPicker(BuildContext context) async {
  final state = GazScope.of(context);
  final picked = await showCityPicker(context);
  if (picked == null || picked == state.city) return;
  await state.setCity(picked);
}
