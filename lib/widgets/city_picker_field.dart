import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'city_selector.dart';

/// A form field that opens the nationwide city picker.
///
/// Depot and rider forms use it instead of a fixed dropdown, so an owner in a
/// town that is not on the shortlist can still type their own city.
class CityPickerField extends StatelessWidget {
  const CityPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final picked = await showCityPicker(context);
    if (picked == null || picked == value) return;
    onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: enabled ? () => _pick(context) : null,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, isDense: true),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value.isEmpty ? '—' : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, color: AppColors.ink),
              ),
            ),
            const Icon(
              Icons.arrow_drop_down_rounded,
              size: 20,
              color: AppColors.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}
