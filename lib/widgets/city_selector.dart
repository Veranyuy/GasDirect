import 'package:flutter/material.dart';

import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// The city pill on the Home header. Tapping it opens the four-city picker;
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

/// Bottom sheet listing Buea, Limbe, Douala and Yaoundé. Returns the chosen
/// city, or null when the customer dismisses it.
Future<String?> showCityPicker(BuildContext context) async {
  final state = GazScope.of(context);
  final strings = MarketStrings(state.language);

  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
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
            const SizedBox(height: 12),
            for (final city in kServiceCities)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: city == state.city
                      ? AppColors.flameSoft
                      : AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: ValueKey('city-option-$city'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.of(sheetContext).pop(city),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            city == state.city
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined,
                            size: 18,
                            color: city == state.city
                                ? AppColors.flame
                                : AppColors.inkFaint,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              strings.cityName(city),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: city == state.city
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Opens the picker and applies the choice to the marketplace.
Future<void> openCityPicker(BuildContext context) async {
  final state = GazScope.of(context);
  final picked = await showCityPicker(context);
  if (picked == null || picked == state.city) return;
  await state.setCity(picked);
}
