import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/distributor_service.dart';
import '../data/location_service.dart';
import '../l10n/legal_strings.dart';
import '../l10n/market_strings.dart';
import '../models/distributor.dart';
import '../models/location.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/payment_phone.dart';
import '../utils/pinned_address.dart';
import '../widgets/city_picker_field.dart';
import '../widgets/depot_photo_field.dart';
import '../widgets/gaz_top_bar.dart';
import '../widgets/legal_links.dart';
import '../widgets/map_backdrop.dart';

/// "Register as a Gas Distributor": the depot details the platform owner
/// reviews. The application always lands pending and the account can only have
/// one, both enforced by the database.
class DistributorApplicationScreen extends StatefulWidget {
  const DistributorApplicationScreen({
    super.key,
    required this.initialCity,
    this.pickPhoto,
    this.locationService,
  });

  final String initialCity;

  /// Injected by tests so picking never opens the system gallery.
  final DepotPhotoPicker? pickPhoto;

  /// Injected by tests so "Use current location" never asks for a real fix.
  final LocationService? locationService;

  @override
  State<DistributorApplicationScreen> createState() =>
      _DistributorApplicationScreenState();
}

class _DistributorApplicationScreenState
    extends State<DistributorApplicationScreen> {
  final TextEditingController _business = TextEditingController();
  final TextEditingController _neighborhood = TextEditingController();
  final TextEditingController _landmark = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _registration = TextEditingController();
  final TextEditingController _brands =
      TextEditingController(text: 'Tradex, Total');
  late String _city = widget.initialCity;
  bool _saving = false;
  bool _prefilled = false;
  String? _error;

  /// The depot's pinned GPS fix, saved with the application so customers are
  /// ranked by their distance to the depot itself, not to its zones.
  double? _latitude;
  double? _longitude;
  bool _locating = false;
  String? _locationError;
  late final LocationService _location;

  /// The shop-front photo picked on the form; it uploads with the application.
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    _location = widget.locationService ?? const GeolocatorLocationService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final state = GazScope.of(context);
    _phone.text = PaymentPhone.pretty(state.paymentPhone);
    _business.text = state.customerName;
  }

  @override
  void dispose() {
    _business.dispose();
    _neighborhood.dispose();
    _landmark.dispose();
    _phone.dispose();
    _registration.dispose();
    _brands.dispose();
    super.dispose();
  }

  List<String> get _brandList => [
        for (final brand in _brands.text.split(','))
          if (brand.trim().isNotEmpty) brand.trim(),
      ];

  Future<void> _submit() async {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    final digits = PaymentPhone.normalize(_phone.text);
    if (_business.text.trim().length < 2 ||
        _neighborhood.text.trim().isEmpty ||
        !PaymentPhone.isCameroonNumber(digits)) {
      setState(() => _error = strings.applicationInvalid);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.applyAsDistributor(
        DistributorApplication(
          businessName: _business.text,
          city: _city,
          neighborhood: _neighborhood.text,
          depotAddress: _landmark.text.trim().isEmpty
              ? _neighborhood.text.trim()
              : _landmark.text,
          phone: digits,
          registrationNumber: _registration.text,
          latitude: _latitude,
          longitude: _longitude,
          brandsCarried: _brandList,
        ),
        photoBytes: _photo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(strings.applicationSent)));
      Navigator.of(context).pop(true);
    } on DistributorException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.failure) {
          DistributorFailure.alreadyRegistered => strings.applicationExists,
          DistributorFailure.invalid => strings.applicationInvalid,
          _ => strings.applicationFailed,
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = strings.applicationFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Pins the depot on the device fix, then names the town and neighbourhood
  /// the fix falls in. Both are only suggestions: the fields stay editable.
  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final fix = await _location.currentPosition();
      if (!mounted) return;
      final pinned = pinnedAddressFor(
        latitude: fix.latitude,
        longitude: fix.longitude,
        preferredCity: _city,
        zones: state.zones,
      );
      setState(() {
        _locating = false;
        _latitude = fix.latitude;
        _longitude = fix.longitude;
        if (pinned.city != null) _city = pinned.city!;
        // Text the owner already typed is never overwritten.
        if (_neighborhood.text.trim().isEmpty &&
            pinned.neighborhood != null) {
          _neighborhood.text = pinned.neighborhood!;
        }
      });
    } on LocationException {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _locationError = strings.locationPinFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = GazScope.of(context);
    final strings = MarketStrings(state.language);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GazTopBar(title: strings.distributorApplyTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: const BoxDecoration(
                                color: AppColors.flameSoft,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.storefront_rounded,
                                size: 19,
                                color: AppColors.flame,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                strings.distributorApplyTitle,
                                style: AppText.cardTitle.copyWith(fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          strings.distributorApplyBody,
                          style: AppText.label.copyWith(height: 1.45),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: DepotPhotoField(
                      strings: strings,
                      bytes: _photo,
                      enabled: !_saving,
                      pickPhoto: widget.pickPhoto,
                      onPick: (bytes) => setState(() => _photo = bytes),
                      onRemove: () => setState(() => _photo = null),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Label(strings.businessName),
                  TextField(
                    key: const ValueKey('distributor-business'),
                    controller: _business,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Molyko Gas Hub',
                    ),
                  ),
                  const SizedBox(height: 12),
                  CityPickerField(
                    key: const ValueKey('distributor-city'),
                    label: strings.cityLabel,
                    value: _city,
                    enabled: !_saving,
                    onChanged: (city) => setState(() => _city = city),
                  ),
                  const SizedBox(height: 12),
                  _LocationPinField(
                    strings: strings,
                    locating: _locating,
                    enabled: !_saving,
                    latitude: _latitude,
                    longitude: _longitude,
                    city: _city,
                    error: _locationError,
                    onUseLocation: _useCurrentLocation,
                  ),
                  const SizedBox(height: 12),
                  _Label(strings.depotNeighborhood),
                  TextField(
                    key: const ValueKey('distributor-neighborhood'),
                    controller: _neighborhood,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(hintText: 'Molyko'),
                  ),
                  const SizedBox(height: 12),
                  _Label(strings.depotLandmark),
                  TextField(
                    key: const ValueKey('distributor-landmark'),
                    controller: _landmark,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Opposite the market, blue gate',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Label(strings.businessPhone),
                  TextField(
                    key: const ValueKey('distributor-phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    decoration: const InputDecoration(hintText: '6XX XX XX XX'),
                  ),
                  const SizedBox(height: 12),
                  _Label(strings.brandsCarried),
                  TextField(
                    key: const ValueKey('distributor-brands'),
                    controller: _brands,
                    decoration: InputDecoration(hintText: strings.brandsHint),
                  ),
                  const SizedBox(height: 12),
                  _Label(strings.registrationNumber),
                  TextField(
                    key: const ValueKey('distributor-registration'),
                    controller: _registration,
                    decoration: const InputDecoration(hintText: 'NIU / RCCM'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB3261E),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  LegalConsentLinks(
                    keyPrefix: 'distributor-legal',
                    intro: LegalStrings(state.language).consentRegistration,
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      key: const ValueKey('submit-distributor'),
                      onPressed: _saving ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.flame,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: AppColors.white,
                              ),
                            )
                          : Text(strings.submitApplication),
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

/// "Use current location" plus what it pinned: the coordinate badge and a small
/// map preview. A depot that never taps it can still type its address.
class _LocationPinField extends StatelessWidget {
  const _LocationPinField({
    required this.strings,
    required this.locating,
    required this.enabled,
    required this.latitude,
    required this.longitude,
    required this.city,
    required this.error,
    required this.onUseLocation,
  });

  final MarketStrings strings;
  final bool locating;
  final bool enabled;
  final double? latitude;
  final double? longitude;
  final String city;
  final String? error;
  final VoidCallback onUseLocation;

  String get _coordinates =>
      '${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)}';

  @override
  Widget build(BuildContext context) {
    final pinned = latitude != null && longitude != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 48,
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const ValueKey('distributor-use-location'),
            onPressed: enabled && !locating ? onUseLocation : null,
            icon: locating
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
              locating ? strings.pinningLocation : strings.pinLocation,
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
            strings.pinLocationHint,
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
            label: strings.locationPinnedLabel,
            coordinates: _coordinates,
            note: strings.locationPinnedNote,
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              key: const ValueKey('distributor-location-map'),
              height: 118,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: MapBackdrop(
                      cityLabel: city,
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
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error!,
            key: const ValueKey('distributor-location-error'),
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

/// "Location pinned • 4.0186, 9.2043": the coordinate the application will save.
class _PinnedLocationBadge extends StatelessWidget {
  const _PinnedLocationBadge({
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
      key: const ValueKey('distributor-location-pinned'),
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

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5, left: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.inkMuted,
        ),
      ),
    );
  }
}
