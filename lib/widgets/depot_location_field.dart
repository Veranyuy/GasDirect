import 'package:flutter/material.dart';

import '../data/location_service.dart';
import '../l10n/market_strings.dart';
import '../models/location.dart';
import '../theme/app_theme.dart';
import 'map_backdrop.dart';

/// "Use current location" for a depot: captures the device fix, then shows the
/// coordinate badge and a small map preview of the spot that will be saved.
///
/// The field only captures the fix; naming the town or filling a text field is
/// the screen's job, because the registration form suggests an address while
/// the portal only corrects the pin.
class DepotLocationField extends StatefulWidget {
  const DepotLocationField({
    super.key,
    required this.strings,
    required this.latitude,
    required this.longitude,
    required this.city,
    required this.onPinned,
    this.locationService,
    this.enabled = true,
    this.keyPrefix = 'distributor',
    this.hint,
    this.previewHeight = 118,
  });

  final MarketStrings strings;

  /// The pinned spot, or null while the depot has none.
  final double? latitude;
  final double? longitude;

  /// Named on the map preview.
  final String city;

  /// Receives every fresh fix; the caller stores it and decides what to fill.
  final ValueChanged<LocationFix> onPinned;

  /// Injected by tests so the button never asks for a real GPS fix.
  final LocationService? locationService;

  final bool enabled;

  /// Prefix for the widget keys, so two forms on different screens stay
  /// addressable ("distributor-use-location", "portal-use-location").
  final String keyPrefix;

  /// Replaces the default "pin the depot's spot" line.
  final String? hint;

  final double previewHeight;

  @override
  State<DepotLocationField> createState() => _DepotLocationFieldState();
}

class _DepotLocationFieldState extends State<DepotLocationField> {
  late final LocationService _location =
      widget.locationService ?? const GeolocatorLocationService();
  bool _locating = false;
  String? _error;

  Future<void> _pin() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final fix = await _location.currentPosition();
      if (!mounted) return;
      setState(() => _locating = false);
      widget.onPinned(fix);
    } on LocationException {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _error = widget.strings.locationPinFailed;
      });
    }
  }

  String get _coordinates =>
      '${widget.latitude!.toStringAsFixed(4)}, '
      '${widget.longitude!.toStringAsFixed(4)}';

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final pinned = widget.latitude != null && widget.longitude != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 48,
          width: double.infinity,
          child: OutlinedButton.icon(
            key: ValueKey('${widget.keyPrefix}-use-location'),
            onPressed: widget.enabled && !_locating ? _pin : null,
            icon: _locating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.flame,
                    ),
                  )
                : const Icon(Icons.my_location_rounded, size: 18),
            label: Text(
              _locating ? strings.pinningLocation : strings.pinLocation,
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.flame,
              side: const BorderSide(color: AppColors.flame, width: 1.4),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: Text(
            widget.hint ?? strings.pinLocationHint,
            style: const TextStyle(
              fontSize: 10.5,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: AppColors.inkFaint,
            ),
          ),
        ),
        if (pinned) ...[
          const SizedBox(height: 10),
          _PinnedLocationBadge(
            key: ValueKey('${widget.keyPrefix}-location-pinned'),
            label: strings.locationPinnedLabel,
            coordinates: _coordinates,
            note: strings.locationPinnedNote,
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              key: ValueKey('${widget.keyPrefix}-location-map'),
              height: widget.previewHeight,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: MapBackdrop(
                      cityLabel: widget.city,
                      neighbourhoodLabels: const [],
                      showLabels: false,
                    ),
                  ),
                  const Icon(
                    Icons.location_on_rounded,
                    size: 36,
                    color: AppColors.flame,
                  ),
                ],
              ),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            key: ValueKey('${widget.keyPrefix}-location-error'),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFB3261E),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Location pinned • 4.0186, 9.2043": the coordinate that will be saved.
class _PinnedLocationBadge extends StatelessWidget {
  const _PinnedLocationBadge({
    super.key,
    required this.label,
    required this.coordinates,
    required this.note,
  });

  final String label;
  final String coordinates;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.flameSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 17,
            color: AppColors.flame,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$label • $coordinates',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: const TextStyle(
                    fontSize: 10.5,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
