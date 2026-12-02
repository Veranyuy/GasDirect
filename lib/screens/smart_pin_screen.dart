import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/location_service.dart';
import '../data/reverse_geocoder.dart';
import '../l10n/gaz_strings.dart';
import '../models/delivery_zone.dart';
import '../models/location.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/pinned_address.dart';
import '../utils/zone_coverage.dart';
import '../widgets/gaz_top_bar.dart';
import '../widgets/map_backdrop.dart';

class SmartPinScreen extends StatefulWidget {
  const SmartPinScreen({
    super.key,
    this.locationService,
    this.reverseGeocoder,
  });

  /// Injectable GPS so widget tests never prompt for a real permission.
  final LocationService? locationService;

  /// Names the spot under the pin; injected by tests, Nominatim otherwise.
  final ReverseGeocoder? reverseGeocoder;

  @override
  State<SmartPinScreen> createState() => _SmartPinScreenState();
}

class _SmartPinScreenState extends State<SmartPinScreen> {
  /// Flat map window, framed on the neighbourhoods the selected depot serves in
  /// the customer's city rather than a fixed Buea/Limbe box.
  double _latCenter = kDefaultLatitude;
  double _lngCenter = kDefaultLongitude;
  double _latSpan = 0.0600;
  double _lngSpan = 0.0800;

  /// The selected depot's zones in [AppState.city]; the only coverage guard.
  List<DeliveryZone> _cityZones = const [];

  late final TextEditingController _controller;
  late final LocationService _location;
  late final ReverseGeocoder _geocoder =
      widget.reverseGeocoder ?? const NominatimReverseGeocoder();
  double _latitude = kDefaultLatitude;
  double _longitude = kDefaultLongitude;
  bool _seeded = false;
  bool _locating = false;

  /// The geocoded name of the spot under the pin, when the lookup answered.
  GeocodedPlace? _place;

  /// Inline GPS feedback shown at the top of the sheet: it never covers the
  /// Confirm button the way a snackbar would, and clears on the next pin move.
  String? _notice;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _location = widget.locationService ?? const GeolocatorLocationService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = GazScope.of(context);
    _cityZones = zonesForCity(state.zones, state.city);
    if (_seeded) return;
    _latitude = state.latitude;
    _longitude = state.longitude;
    _controller.text = state.landmark;
    _frameOn(_cityZones);
    // A pin saved in another city has no place on this map, so it is re-seeded
    // on the closest neighbourhood this city's depot serves.
    if (_cityZones.isNotEmpty && !_insideWindow) {
      final zone = zoneForPin(_cityZones, _latitude, _longitude, maxKm: null);
      if (zone != null) {
        _latitude = zone.latitude;
        _longitude = zone.longitude;
        _controller.text = '';
      }
    }
    _seeded = true;
  }

  bool get _insideWindow =>
      _latitude >= _latCenter - _latSpan / 2 &&
      _latitude <= _latCenter + _latSpan / 2 &&
      _longitude >= _lngCenter - _lngSpan / 2 &&
      _longitude <= _lngCenter + _lngSpan / 2;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Frames the map on [zones], so every town gets the window its own depot
  /// covers instead of the launch cities' rectangle.
  void _frameOn(List<DeliveryZone> zones) {
    if (zones.isEmpty) {
      _latCenter = _latitude;
      _lngCenter = _longitude;
      _latSpan = 0.0600;
      _lngSpan = 0.0800;
      return;
    }
    var minLat = zones.first.latitude;
    var maxLat = minLat;
    var minLng = zones.first.longitude;
    var maxLng = minLng;
    for (final zone in zones) {
      minLat = math.min(minLat, zone.latitude);
      maxLat = math.max(maxLat, zone.latitude);
      minLng = math.min(minLng, zone.longitude);
      maxLng = math.max(maxLng, zone.longitude);
    }
    _latCenter = (minLat + maxLat) / 2;
    _lngCenter = (minLng + maxLng) / 2;
    _latSpan = math.max((maxLat - minLat) * 1.6, 0.0400);
    _lngSpan = math.max((maxLng - minLng) * 1.6, 0.0500);
  }

  /// The zone the pin is priced with, or null when this city has no zone near
  /// it — which is the whole guardrail.
  DeliveryZone? _pinZone(List<DeliveryZone> zones) =>
      zoneForPin(zones, _latitude, _longitude);

  Offset _pinOffset(Size size) => Offset(
        size.width * (0.5 + (_longitude - _lngCenter) / _lngSpan),
        size.height * (0.5 - (_latitude - _latCenter) / _latSpan),
      );

  void _placeAt(Offset local, Size size) {
    final dx = local.dx.clamp(20.0, size.width - 20);
    final dy = local.dy.clamp(24.0, size.height - 24);
    setState(() {
      _notice = null;
      // A name belongs to the spot it was read from, not to the new pin.
      _place = null;
      _longitude = _lngCenter + (dx / size.width - 0.5) * _lngSpan;
      _latitude = _latCenter - (dy / size.height - 0.5) * _latSpan;
    });
  }

  /// Drops the pin on the device fix. The existing coverage guardrail then
  /// prices the zone, and keeps Confirm disabled when the pin lands in a spot
  /// the selected depot cannot price.
  Future<void> _usePresentLocation() async {
    if (_locating) return;
    final state = GazScope.of(context);
    final t = state.t;
    final zones = zonesForCity(state.zones, state.city);
    setState(() {
      _locating = true;
      _notice = null;
    });
    try {
      final fix = await _location.currentPosition();
      if (!mounted) return;
      final covered = zoneForPin(zones, fix.latitude, fix.longitude) != null;
      // Rank the storefront on the fix right away; confirming the pin only
      // saves the address, so Home already has the distances when it returns.
      state.applyLocationFix(fix.latitude, fix.longitude);
      setState(() {
        _locating = false;
        _latitude = fix.latitude;
        _longitude = fix.longitude;
        if (covered) {
          _latCenter = fix.latitude;
          _lngCenter = fix.longitude;
        }
        _notice = covered ? t.locationSynced : t.locationOutOfArea;
      });
      // The exact fix is already on screen and priced; the name only adds
      // detail, so a slow or offline lookup never holds the sheet up.
      final place = await _geocoder.lookup(fix.latitude, fix.longitude);
      if (!mounted || place == null) return;
      setState(() => _place = place);
    } on LocationException catch (error) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _notice = t.locationFailure(error.reason);
      });
    }
  }

  /// "Down Beach, Limbe" from the lookup, or null while the name is unknown.
  String? get _placeLabel {
    final place = _place;
    if (place == null) return null;
    final area = (place.neighborhood ?? place.street ?? '').trim();
    final city = canonicalCityName(place.city) ?? '';
    final parts = [if (area.isNotEmpty) area, if (city.isNotEmpty) city];
    return parts.isEmpty ? null : parts.join(', ');
  }

  /// [zone] is null unless the pin is covered and priced, so it is the whole
  /// guard: the sheet never offers Confirm without a zone.
  void _confirm(AppState state, DeliveryZone? zone) {
    if (zone == null) return;
    state.confirmLocation(
      landmark: _controller.text,
      latitude: _latitude,
      longitude: _longitude,
      zoneName: zone.name,
    );
    Navigator.of(context).pop();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final t = state.t;
    // The selected depot's zones in this city are the coverage: the pin is
    // priced by the nearest one, and no zone means nothing can be delivered.
    final zone = _pinZone(_cityZones);
    final covered = zone != null;
    final zoneLabel = zone?.name ?? t.outsideCoverage;

    return Scaffold(
      backgroundColor: AppColors.mapBase,
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      children: [
                        _RoundBackButton(
                          tooltip: t.back,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        const Spacer(),
                        Column(
                          children: [
                            MapControlButton(
                              icon: Icons.search_rounded,
                              tooltip: t.searchArea,
                              onPressed: () => _notify(t.searchArea),
                            ),
                            const SizedBox(height: 10),
                            MapControlButton(
                              icon: Icons.tune_rounded,
                              tooltip: t.mapFilters,
                              onPressed: () => _notify(t.mapFilters),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final size = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        final pin = _pinOffset(size);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (details) =>
                              _placeAt(details.localPosition, size),
                          onPanUpdate: (details) =>
                              _placeAt(pin + details.delta, size),
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: MapBackdrop(
                                  cityLabel: state.city,
                                  neighbourhoodLabels: [
                                    for (final row in _cityZones)
                                      if (row.neighborhood.isNotEmpty)
                                        row.neighborhood,
                                  ],
                                ),
                              ),
                              // Centred on the pin so the flame tip marks the
                              // exact coordinate, whatever the label is.
                              Positioned(
                                left: pin.dx,
                                top: pin.dy - 72,
                                child: FractionalTranslation(
                                  translation: const Offset(-0.5, 0),
                                  child: IgnorePointer(
                                    child: _GasPinBadge(label: zoneLabel),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  // Room for the location sheet, so the visible map (and the
                  // pin) stays above it instead of underneath.
                  const SizedBox(height: 240),
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 0,
            right: 16,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 74),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _PresentLocationChip(
                    busy: _locating,
                    label: t.usePresentLocation,
                    busyLabel: t.locating,
                    onTap: _usePresentLocation,
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _LocationSheet(
              strings: t,
              controller: _controller,
              coordinates:
                  '${_latitude.toStringAsFixed(4)}, ${_longitude.toStringAsFixed(4)}',
              placeLabel: _placeLabel,
              zoneLabel: zoneLabel,
              fee: zone?.feeFcfa,
              covered: covered,
              message: _notice ?? (covered ? null : t.outsideCoverageBanner),
              onConfirm: () => _confirm(state, zone),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresentLocationChip extends StatelessWidget {
  const _PresentLocationChip({
    required this.busy,
    required this.label,
    required this.busyLabel,
    required this.onTap,
  });

  final bool busy;
  final String label;
  final String busyLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: floatingShadow,
      ),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: busy ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.flame,
                    ),
                  )
                else
                  const Icon(
                    Icons.my_location_rounded,
                    size: 15,
                    color: AppColors.flame,
                  ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    busy ? busyLabel : label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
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

class _RoundBackButton extends StatelessWidget {
  const _RoundBackButton({required this.onTap, required this.tooltip});

  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: AppColors.white,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
          ),
        ),
      ),
    );
  }
}

/// Inline feedback above the sheet: coverage, GPS success or GPS failure.
class _PinNotice extends StatelessWidget {
  const _PinNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(14),
        boxShadow: floatingShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.flame,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GasPinBadge extends StatelessWidget {
  const _GasPinBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.flame,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.white, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40FF5A1F),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(
            Icons.local_fire_department_rounded,
            color: AppColors.white,
            size: 28,
          ),
        ),
        CustomPaint(
          size: const Size(14, 10),
          painter: _PinTailPainter(),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: floatingShadow,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _PinTailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = AppColors.flame);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LocationSheet extends StatelessWidget {
  const _LocationSheet({
    required this.strings,
    required this.controller,
    required this.coordinates,
    this.placeLabel,
    required this.zoneLabel,
    required this.fee,
    required this.covered,
    required this.message,
    required this.onConfirm,
  });

  final GazStrings strings;
  final TextEditingController controller;
  final String coordinates;

  /// The geocoded area and town, when the reverse lookup answered.
  final String? placeLabel;
  final String zoneLabel;

  /// Fee of the zone under the pin, null while the pin is out of coverage.
  final int? fee;
  final bool covered;
  final String? message;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A121417),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD8DCE1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (message != null) ...[
                const SizedBox(height: 10),
                _PinNotice(message: message!),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.open_with_rounded,
                    size: 13,
                    color: AppColors.inkFaint,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      strings.dragPinHint,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.inkFaint,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                textInputAction: TextInputAction.done,
                style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
                decoration: InputDecoration(
                  hintText: strings.landmarkHint,
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: AppColors.inkFaint,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.white,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.flame, width: 1.4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                strings.deliveryLocation(coordinates),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.inkMuted,
                ),
              ),
              if (placeLabel != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    placeLabel!,
                    key: const ValueKey('pin-place-label'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      zoneLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: covered ? AppColors.ink : AppColors.flame,
                      ),
                    ),
                  ),
                  if (fee != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      fcfa(fee!),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: covered ? onConfirm : null,
                  child: Text(strings.confirmLocation),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
